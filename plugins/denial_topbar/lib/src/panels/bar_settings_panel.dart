import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;

import 'package:denial_flutter_sdk/models.dart' show PanelEdge;
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/state.dart' show displayLayoutProvider;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_shell_kit/detached_run.dart';
import 'package:denial_shell_kit/kit_controls.dart';
import 'package:denial_shell_kit/kit_custom_modules.dart';
import 'package:denial_shell_kit/kit_dock_link.dart';
import 'package:denial_shell_kit/kit_glass.dart';
import 'package:denial_shell_kit/kit_host.dart';
import 'package:denial_shell_kit/kit_l10n.dart';
import 'package:denial_shell_kit/kit_material.dart';
import 'package:denial_shell_kit/kit_module_editor.dart';
import 'package:denial_shell_kit/kit_module_schema.dart';
import 'package:denial_shell_kit/kit_motion.dart';
import 'package:denial_shell_kit/kit_options_ui.dart';
import 'package:denial_shell_kit/kit_part.dart';
import 'package:denial_shell_kit/kit_pressable.dart';
import 'package:denial_shell_kit/kit_settings.dart';
import 'package:denial_shell_kit/kit_settings_ui.dart';
import 'package:denial_shell_kit/kit_store.dart';
import 'package:denial_shell_kit/kit_style.dart';
import 'package:denial_shell_kit/kit_tiles.dart';
import 'package:denial_shell_kit/shell_preset.dart';
import 'package:flutter/material.dart'
    show Colors, Icons, InputBorder, InputDecoration, Material, TextField;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_icons.dart';
import '../bar_preferences.dart';
import '../bar_reserve.dart';
import '../bar_segments.dart';
import '../bar_settings.dart';
import '../tray_fold_bar.dart'
    show TrayFoldBus, canonicalTrayItemKey, showTrayItemTierMenu, trayFoldModeLabel;
import '../bar_tokens.dart';
import '../island/island.dart'
    show
        islandHomeActionCatalog,
        islandHomeActions,
        setIslandHomeActions;
import '../island/island_options.dart';
import '../l10n.dart';
import '../system_menu_icon.dart';
import '../tray_names.dart';
import 'look_page.dart';
import 'mac_kit.dart' show macBlue, macOrange, macPurple;
import 'part_drop.dart';

part 'bar_layout_page.dart';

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
        'Shell',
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
  ];
  kitSettingsPages.register(pages);
  registerLookPage();
  registerKitModuleStudioPage();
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

  void _changed() {
    if (mounted) setState(() {});
  }

  void _restoreBarDefaults() {
    kitSaturate.value = true;
    kitGlassRefraction.value = 1.0;
    kitGlassRim.value = 1.0;
    kitGlassBlur.value = 1.0;
    kitDockGlassRefraction.value = null;
    kitTileRegistry.loadCustomJson(const <Object>[]);
    kitCustomBarModules.loadJson(const <Object>[]);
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
    kitGlassTint.addListener(_changed);
    kitGlassBatterySaver.addListener(_changed);
    kitSpeed.addListener(_changed);
    kitPanelStyle.addListener(_changed);
    kitWidgetStyle.addListener(_changed);
    kitBarMode.addListener(_changed);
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
    kitGlassTint.removeListener(_changed);
    kitGlassBatterySaver.removeListener(_changed);
    kitSpeed.removeListener(_changed);
    kitPanelStyle.removeListener(_changed);
    kitWidgetStyle.removeListener(_changed);
    kitBarMode.removeListener(_changed);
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
          kitDock,
          kitBarMode,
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
                step: 0.5,
                enabled: !kitGlassFollowSystem.value,
                commitOnRelease: false,
                text: (v) => v <= 0.25
                    ? context.tr('Clear glass')
                    : v >= 0.75
                    ? context.tr('Tinted')
                    : context.tr('Balanced'),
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
                    step: 0.1,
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
                    step: 0.1,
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
                    step: 0.1,
                    commitOnRelease: false,
                    text: (v) => '${(v * 100).round()}%',
                    resetLabel: context.tr('Reset'),
                    onReset: (kitGlassBlur.value - 1.0).abs() > 0.01
                        ? () => kitGlassBlur.value = 1.0
                        : null,
                    onChanged: (v) => kitGlassBlur.value = v,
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
            value: kitBarMode.value,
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
            onChanged: (mode) => kitBarMode.value = mode,
          ),
          KitSettingsToggle(
            label: context.tr('Show the Dock'),
            value: kitDockEnabled.value,
            onChanged: (v) => kitDockEnabled.value = v,
          ),
        ],
      ),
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

  String _why(BuildContext context, IslandWhy why) => context.tr(switch (why) {
    IslandWhy.barHidden => 'The bar is hidden.',
    IslandWhy.barNotOnTop =>
      'The island needs the bar at the top of the screen.',
    IslandWhy.islandOff => 'Turn on the Dynamic Island first.',
    IslandWhy.islandOnly =>
      'Always shown while the bar is reduced to its island.',
    IslandWhy.needsFade => 'Only while the island fades under the pointer.',
    IslandWhy.needsNotifications => 'Only while notifications show here.',
    IslandWhy.needsTwoLive =>
      'Needs two of Now Playing, Timer, Screen recording and Downloads.',
    IslandWhy.needsPages =>
      'Needs two activities to turn between, or one and the home panel.',
    IslandWhy.needsPanel => 'Needs an activity that opens a panel.',
    IslandWhy.fadesOnHover =>
      'Disabled while the island fades under the pointer.',
  });

  List<Widget> _island(BuildContext context, BarSettings s, _Save save) {
    final hostSide = ref.watch(
      shellSettingsProvider.select((v) => effectiveTopBarSide(v.layout)),
    );
    final side = s.barSide.resolve(hostSide);
    final isTop = side == PanelEdge.top || side == PanelEdge.hidden;
    final options = IslandOptions(s, mode: kitBarModeInForce, top: isTop);
    final absent = options.present ? null : options[IslandOption.media].why;
    String? note(IslandOption option) {
      final why = options[option].why;
      return why == null || why == absent ? null : _why(context, why);
    }

    KitSettingsToggle toggle(IslandOption option, String label) {
      final state = options[option];
      return KitSettingsToggle(
        label: context.tr(label),
        value: state.on,
        enabled: state.enabled,
        note: note(option),
        onChanged: (v) => save(
          (s) => IslandOptions(s, mode: options.mode, top: isTop)
              .set(option, v),
        ),
      );
    }

    return <Widget>[
      if (absent != null)
        KitSettingsBanner(
          message: _why(context, absent),
          accentTone: absent == IslandWhy.islandOff,
          actionLabel: absent == IslandWhy.islandOff
              ? kitTr(context, 'Enable')
              : null,
          onAction: absent == IslandWhy.islandOff
              ? () => save(
                  (s) => IslandOptions(s, mode: options.mode, top: isTop)
                      .set(IslandOption.shown, true),
                )
              : null,
        )
      else if (options.workspacesLost)
        KitSettingsBanner(
          message: context.tr(
            'The workspace switcher is set to ride in the island, so it shows nowhere while the island is off.',
          ),
          accentTone: true,
        )
      else
        KitSettingsBanner(
          message: context.tr(
            'Pressing and holding opens it too; click outside or press Esc to close it.',
          ),
        ),
      KitSettingsSection(
        title: context.tr('Dynamic Island'),
        note: context.tr(
          'The island sits in the middle of a bar at the top of the screen. Click or tap it to open the activity; drag down to pull it open.',
        ),
        children: <Widget>[
          toggle(IslandOption.shown, 'Show Dynamic Island'),
          KitSettingsToggle(
            label: context.tr('Notch-style island'),
            value: s.islandNotch,
            enabled: options.present,
            note: options.present
                ? context.tr(
                    'Fuses the island to the top screen edge with curved notch ears.',
                  )
                : note(IslandOption.shown),
            onChanged: (v) => save((s) => s.copyWith(islandNotch: v)),
          ),
          _InlineTextSettingRow(
            label: context.tr('Idle notch label'),
            note: context.tr('Optional text displayed inside the resting island.'),
            hint: context.tr('Default (blank)'),
            value: s.islandNotchLabel ?? '',
            enabled: options.present,
            maxLength: 32,
            onChanged: (v) => save((s) => s.copyWith(islandNotchLabel: v)),
          ),
          toggle(IslandOption.hoverPeek, 'Open when the pointer rests on it'),
          KitSettingsPair(
            first: KitSettingsSlider(
              label: context.tr('Hover intent delay'),
              value: s.islandHoverIntentMs.toDouble(),
              min: BarMetric.islandHoverIntentMsMin.toDouble(),
              max: BarMetric.islandHoverIntentMsMax.toDouble(),
              step: 20,
              enabled: options.inForce(IslandOption.hoverPeek),
              text: (v) => context.tr('{} ms', v.round()),
              onReset: s.islandHoverIntentMs != BarMetric.islandHoverIntentMs
                  ? () => save(
                      (s) => s.copyWith(
                        islandHoverIntentMs: BarMetric.islandHoverIntentMs,
                      ),
                    )
                  : null,
              onChanged: (v) =>
                  save((s) => s.copyWith(islandHoverIntentMs: v.round())),
            ),
            second: KitSettingsSlider(
              label: context.tr('Leave grace delay'),
              value: s.islandLeaveGraceMs.toDouble(),
              min: BarMetric.islandLeaveGraceMsMin.toDouble(),
              max: BarMetric.islandLeaveGraceMsMax.toDouble(),
              step: 10,
              enabled: options.present,
              text: (v) => context.tr('{} ms', v.round()),
              onReset: s.islandLeaveGraceMs != BarMetric.islandLeaveGraceMs
                  ? () => save(
                      (s) => s.copyWith(
                        islandLeaveGraceMs: BarMetric.islandLeaveGraceMs,
                      ),
                    )
                  : null,
              onChanged: (v) =>
                  save((s) => s.copyWith(islandLeaveGraceMs: v.round())),
            ),
          ),
          toggle(IslandOption.hoverFade, 'Fade away under the pointer'),
          toggle(IslandOption.cursorAbsorb, 'Absorb cursor on hover'),
          KitSettingsPair(
            first: KitSettingsSlider(
              label: context.tr('Fade after the pointer rests for'),
              value: s.islandFadeDelayMs.toDouble(),
              min: BarMetric.islandFadeDelayMsMin.toDouble(),
              max: BarMetric.islandFadeDelayMsMax.toDouble(),
              step: 50,
              enabled: options[IslandOption.fadeDelay].enabled,
              note: note(IslandOption.fadeDelay),
              text: (v) => context.tr('{} ms', v.round()),
              onChanged: (v) =>
                  save((s) => s.copyWith(islandFadeDelayMs: v.round())),
            ),
            second: KitSettingsSlider(
              label: context.tr('Press and hold to open after'),
              value: s.islandLongPressMs.toDouble(),
              min: BarMetric.islandLongPressMsMin.toDouble(),
              max: BarMetric.islandLongPressMsMax.toDouble(),
              step: 10,
              enabled: options[IslandOption.longPress].enabled,
              note: note(IslandOption.longPress),
              text: (v) => context.tr('{} ms', v.round()),
              onChanged: (v) =>
                  save((s) => s.copyWith(islandLongPressMs: v.round())),
            ),
          ),
          KitSettingsSegmentedRow<BarIslandScrollAction>(
            label: context.tr('Scroll action'),
            enabled: options.present,
            value: s.islandScrollAction,
            onReset: s.islandScrollAction != BarIslandScrollAction.volume
                ? () => save(
                    (s) => s.copyWith(
                      islandScrollAction: BarIslandScrollAction.volume,
                    ),
                  )
                : null,
            options: <KitSegmentOption<BarIslandScrollAction>>[
              KitSegmentOption<BarIslandScrollAction>(
                value: BarIslandScrollAction.volume,
                label: context.tr('Volume'),
              ),
              KitSegmentOption<BarIslandScrollAction>(
                value: BarIslandScrollAction.brightness,
                label: context.tr('Brightness'),
              ),
              KitSegmentOption<BarIslandScrollAction>(
                value: BarIslandScrollAction.track,
                label: context.tr('Track'),
              ),
              KitSegmentOption<BarIslandScrollAction>(
                value: BarIslandScrollAction.none,
                label: context.tr('None'),
              ),
            ],
            onChanged: (v) => save((s) => s.copyWith(islandScrollAction: v)),
          ),
          KitSettingsSlider(
            label: context.tr('Scroll step'),
            value: s.islandScrollStep,
            min: BarMetric.islandScrollStepMin,
            max: BarMetric.islandScrollStepMax,
            step: 0.01,
            enabled:
                options.present &&
                (s.islandScrollAction == BarIslandScrollAction.volume ||
                    s.islandScrollAction == BarIslandScrollAction.brightness),
            text: (v) => '${(v * 100).round()}%',
            onReset:
                (s.islandScrollStep - BarMetric.islandScrollStep).abs() > 0.005
                ? () => save(
                    (s) => s.copyWith(
                      islandScrollStep: BarMetric.islandScrollStep,
                    ),
                  )
                : null,
            onChanged: (v) => save((s) => s.copyWith(islandScrollStep: v)),
          ),
          KitSettingsSlider(
            label: context.tr('Width at rest'),
            value: s.islandWidth.toDouble(),
            min: BarMetric.islandWidthMin.toDouble(),
            max: BarMetric.islandWidthMax.toDouble(),
            step: 10,
            enabled: options.present,
            text: (v) => v.round() == BarMetric.islandWidth
                ? context.tr('As the look has it')
                : '${v.round()}%',
            onReset: s.islandWidth != BarMetric.islandWidth
                ? () => save((s) => s.copyWith(islandWidth: BarMetric.islandWidth))
                : null,
            onChanged: (v) => save((s) => s.copyWith(islandWidth: v.round())),
          ),
        ],
      ),
      KitSettingsSection(
        title: context.tr('Live Activities'),
        note: context.tr(
          'Denial still shows its own volume and brightness display: a plugin cannot replace it.',
        ),
        children: <Widget>[
          toggle(IslandOption.media, 'Now Playing'),
          KitSettingsToggle(
            label: context.tr('Show track lyrics'),
            value: s.islandLyricsEnabled,
            enabled: options.inForce(IslandOption.media),
            onReset: !s.islandLyricsEnabled
                ? () => save((s) => s.copyWith(islandLyricsEnabled: true))
                : null,
            onChanged: (v) => save((s) => s.copyWith(islandLyricsEnabled: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Fetch online lyrics'),
            note: context.tr(
              'Look up synced lyrics online when local metadata has none.',
            ),
            value: s.islandOnlineLyrics,
            enabled:
                options.inForce(IslandOption.media) && s.islandLyricsEnabled,
            onReset: s.islandOnlineLyrics
                ? () => save((s) => s.copyWith(islandOnlineLyrics: false))
                : null,
            onChanged: (v) => save((s) => s.copyWith(islandOnlineLyrics: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Show lyrics in compact pill'),
            note: context.tr(
              'Show the active lyric line beside the artwork in the compact media island.',
            ),
            value: s.islandCompactLyrics,
            enabled:
                options.inForce(IslandOption.media) && s.islandLyricsEnabled,
            onReset: s.islandCompactLyrics
                ? () => save((s) => s.copyWith(islandCompactLyrics: false))
                : null,
            onChanged: (v) => save((s) => s.copyWith(islandCompactLyrics: v)),
          ),
          toggle(IslandOption.notifications, 'Notifications'),
          toggle(IslandOption.charging, 'Charging and low battery'),
          toggle(IslandOption.hud, 'Volume and brightness'),
          KitSettingsSlider(
            label: context.tr('HUD hold duration'),
            value: s.islandHudHoldMs.toDouble(),
            min: BarMetric.islandHudHoldMsMin.toDouble(),
            max: BarMetric.islandHudHoldMsMax.toDouble(),
            step: 100,
            enabled: options.inForce(IslandOption.hud),
            text: (v) => context.tr('{} ms', v.round()),
            onReset: s.islandHudHoldMs != BarMetric.islandHudHoldMs
                ? () => save(
                    (s) => s.copyWith(islandHudHoldMs: BarMetric.islandHudHoldMs),
                  )
                : null,
            onChanged: (v) =>
                save((s) => s.copyWith(islandHudHoldMs: v.round())),
          ),
          toggle(IslandOption.recording, 'Screen recording'),
          toggle(IslandOption.timer, 'Timer'),
          toggle(IslandOption.progress, 'Downloads and file copies'),
          toggle(IslandOption.status, 'Bluetooth, Wi-Fi and Focus changes'),
          KitSettingsSlider(
            label: context.tr('Status hold duration'),
            value: s.islandStatusHoldMs.toDouble(),
            min: BarMetric.islandStatusHoldMsMin.toDouble(),
            max: BarMetric.islandStatusHoldMsMax.toDouble(),
            step: 100,
            enabled: options.inForce(IslandOption.status),
            text: (v) => context.tr('{} ms', v.round()),
            onReset: s.islandStatusHoldMs != BarMetric.islandStatusHoldMs
                ? () => save(
                    (s) => s.copyWith(
                      islandStatusHoldMs: BarMetric.islandStatusHoldMs,
                    ),
                  )
                : null,
            onChanged: (v) =>
                save((s) => s.copyWith(islandStatusHoldMs: v.round())),
          ),
          KitSettingsSlider(
            label: context.tr('Keep a notification for'),
            enabled: options[IslandOption.noticeHold].enabled,
            note: note(IslandOption.noticeHold),
            value: s.islandNoticeSeconds.toDouble().clamp(2, 12),
            min: 2,
            max: 12,
            step: 1,
            text: (v) => context.tr('{} s', v.round()),
            onReset: s.islandNoticeSeconds != 5
                ? () => save((s) => s.copyWith(islandNoticeSeconds: 5))
                : null,
            onChanged: (v) =>
                save((s) => s.copyWith(islandNoticeSeconds: v.round())),
          ),
        ],
      ),
      KitSettingsSection(
        title: context.tr('Several Activities'),
        note: context.tr(
          'Downloads and file copies come from applications that report progress to docks. Timers start from the Timer control in Control Centre or from the home card.',
        ),
        children: <Widget>[
          toggle(IslandOption.split, 'Show other activities beside the island'),
          toggle(IslandOption.swipe, 'Swipe sideways to switch activities'),
          toggle(IslandOption.home, 'Open a home card from the resting island'),
          KitSettingsSegmentedRow<int>(
            label: context.tr('Timers on the home card'),
            enabled:
                options.inForce(IslandOption.home) &&
                options.inForce(IslandOption.timer),
            note:
                options.inForce(IslandOption.home) &&
                    options.inForce(IslandOption.timer)
                ? null
                : context.tr('Needs the home card and the Timer activity.'),
            value: s.islandTimerSet,
            options: <KitSegmentOption<int>>[
              for (var i = 0; i < BarMetric.islandTimerSets.length; i++)
                KitSegmentOption<int>(
                  value: i,
                  label: BarMetric.islandTimerSets[i].join(' · '),
                ),
            ],
            onChanged: (v) => save((s) => s.copyWith(islandTimerSet: v)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        context.tr('Home card shortcuts'),
                        style: KitSettingsType.rowLabel(context),
                      ),
                    ),
                    Text(
                      options.inForce(IslandOption.home)
                          ? context.tr('Pick up to 5')
                          : context.tr('Turn on the home card first.'),
                      style: KitSettingsType.note(context),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ValueListenableBuilder<List<String>>(
                  valueListenable: islandHomeActions,
                  builder: (context, selected, _) => Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: <Widget>[
                      for (final item in islandHomeActionCatalog)
                        KitSettingsChip(
                          label: context.tr(item.$2),
                          selected: selected.contains(item.$1),
                          enabled: options.inForce(IslandOption.home),
                          onTap: () {
                            final on = selected.contains(item.$1);
                            if (on && selected.length <= 1) return;
                            if (!on && selected.length >= 5) return;
                            final next = on
                                ? selected
                                      .where((id) => id != item.$1)
                                      .toList()
                                : <String>[...selected, item.$1];
                            setIslandHomeActions(next);
                          },
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ];
  }

  List<Widget> _workspaces(BuildContext context, BarSettings s, _Save save) {
    final layout = ref.watch(shellSettingsProvider.select((v) => v.layout));
    final shell = ref.read(shellSettingsProvider.notifier);
    final placement = s.workspacesShownIn;
    final shown = placement != BarWorkspacePlacement.hidden;
    final previewModified =
        !s.workspacePreview ||
        s.workspacePreviewMode != BarWorkspacePreviewMode.overview ||
        s.workspacePreviewDelayMs != BarMetric.workspacePreviewDelayMs ||
        !s.workspacePreviewHoverClose ||
        s.workspacePreviewLeaveGraceMs != BarMetric.workspacePreviewLeaveGraceMs;
    final overviewModified =
        !s.overviewShowMinimised ||
        !s.overviewShowWallpaper ||
        !s.overviewCloseOnSwitch ||
        !s.overviewMiddleClickCloses ||
        !s.overviewLiveCurrentWorkspace ||
        !s.overviewLiveOtherWorkspaces ||
        s.overviewLiveLimit != BarMetric.overviewLiveLimit ||
        s.overviewShowWindowTitles != BarOverviewWindowTitles.hover ||
        s.overviewCardSize != BarOverviewCardSize.standard ||
        s.overviewCardWidth != 300;
    final maxNamedIndex = s.workspaceNames.keys.fold<int>(0, math.max);
    final nameSlots = math.max(layout.workspaceCount, maxNamedIndex);

    return <Widget>[
      KitSettingsSection(
        title: context.tr('Indicator'),
        note: context.tr(
          'In the overview, tap a desktop to go there, or drag a window onto another desktop to move it. Hold or right-click the indicator to open it at any time.',
        ),
        children: <Widget>[
          KitSettingsSegmentedRow<BarWorkspacePlacement?>(
            label: context.tr('Show in'),
            value: placement,
            options: <KitSegmentOption<BarWorkspacePlacement?>>[
              KitSegmentOption<BarWorkspacePlacement?>(
                value: BarWorkspacePlacement.island,
                label: context.tr('Island'),
              ),
              KitSegmentOption<BarWorkspacePlacement?>(
                value: BarWorkspacePlacement.leading,
                label: context.tr('Left'),
              ),
              KitSegmentOption<BarWorkspacePlacement?>(
                value: BarWorkspacePlacement.trailing,
                label: context.tr('Right'),
              ),
              KitSegmentOption<BarWorkspacePlacement?>(
                value: BarWorkspacePlacement.hidden,
                label: context.tr('Hidden'),
              ),
            ],
            onChanged: (v) {
              if (v != null) save((s) => s.withWorkspacePlacement(v));
            },
          ),
          KitSettingsSegmentedRow<WorkspaceLabelStyle>(
            label: context.tr('Style'),
            enabled: shown,
            expanded: true,
            note: shown
                ? null
                : context.tr(
                    'Choose where to show the workspace switcher above first.',
                  ),
            value: s.workspaceIndicatorStyle,
            onReset: s.workspaceIndicatorStyle != WorkspaceLabelStyle.dots
                ? () => save(
                    (s) => s.copyWith(
                      workspaceIndicatorStyle: WorkspaceLabelStyle.dots,
                    ),
                  )
                : null,
            options: <KitSegmentOption<WorkspaceLabelStyle>>[
              KitSegmentOption<WorkspaceLabelStyle>(
                value: WorkspaceLabelStyle.dots,
                label: context.tr('Dots'),
              ),
              KitSegmentOption<WorkspaceLabelStyle>(
                value: WorkspaceLabelStyle.numbers,
                label: context.tr('Numbers'),
              ),
              KitSegmentOption<WorkspaceLabelStyle>(
                value: WorkspaceLabelStyle.roman,
                label: context.tr('Roman'),
              ),
              KitSegmentOption<WorkspaceLabelStyle>(
                value: WorkspaceLabelStyle.kanji,
                label: context.tr('Kanji'),
              ),
              KitSegmentOption<WorkspaceLabelStyle>(
                value: WorkspaceLabelStyle.pills,
                label: context.tr('Pills'),
              ),
            ],
            onChanged: (v) =>
                save((s) => s.copyWith(workspaceIndicatorStyle: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Show empty workspaces'),
            value: s.workspaceShowEmpty,
            enabled: shown,
            onChanged: (v) => save((s) => s.copyWith(workspaceShowEmpty: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Show window dots'),
            value: s.workspaceShowWindowDots,
            enabled: shown,
            onChanged: (v) =>
                save((s) => s.copyWith(workspaceShowWindowDots: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Tap active workspace to open overview'),
            value: s.workspaceTapActiveOpensOverview,
            enabled: shown,
            onChanged: (v) =>
                save((s) => s.copyWith(workspaceTapActiveOpensOverview: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Scroll or swipe on the indicator to switch'),
            value: s.workspaceScroll,
            enabled: shown,
            note: shown
                ? null
                : context.tr(
                    'Choose where to show the workspace switcher above first.',
                  ),
            onChanged: (v) => save((s) => s.copyWith(workspaceScroll: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Wrap around when scrolling past ends'),
            value: s.workspaceScrollWrap,
            enabled: shown && s.workspaceScroll,
            onChanged: (v) => save((s) => s.copyWith(workspaceScrollWrap: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Reverse scroll direction'),
            value: s.workspaceScrollReverse,
            enabled: shown && s.workspaceScroll,
            onChanged: (v) =>
                save((s) => s.copyWith(workspaceScrollReverse: v)),
          ),
        ],
      ),
      KitSettingsSection(
        title: context.tr('Hover Preview'),
        onReset: previewModified
            ? () => save(
                (s) => s.copyWith(
                  workspacePreview: true,
                  workspacePreviewMode: BarWorkspacePreviewMode.overview,
                  workspacePreviewDelayMs: BarMetric.workspacePreviewDelayMs,
                  workspacePreviewHoverClose: true,
                  workspacePreviewLeaveGraceMs:
                      BarMetric.workspacePreviewLeaveGraceMs,
                ),
              )
            : null,
        children: <Widget>[
          KitSettingsToggle(
            label: context.tr('Show preview when the pointer rests'),
            value: s.workspacePreview,
            enabled: shown,
            note: shown
                ? null
                : context.tr(
                    'Choose where to show the workspace switcher above first.',
                  ),
            onChanged: (v) => save((s) => s.copyWith(workspacePreview: v)),
          ),
          KitSettingsSegmentedRow<BarWorkspacePreviewMode>(
            label: context.tr('Preview mode'),
            enabled: shown && s.workspacePreview,
            value: s.workspacePreviewMode,
            options: <KitSegmentOption<BarWorkspacePreviewMode>>[
              KitSegmentOption<BarWorkspacePreviewMode>(
                value: BarWorkspacePreviewMode.overview,
                label: context.tr('Overview'),
              ),
              KitSegmentOption<BarWorkspacePreviewMode>(
                value: BarWorkspacePreviewMode.focusedSpace,
                label: context.tr('Focused space'),
              ),
              KitSegmentOption<BarWorkspacePreviewMode>(
                value: BarWorkspacePreviewMode.tooltip,
                label: context.tr('Tooltip'),
              ),
            ],
            onChanged: (v) =>
                save((s) => s.copyWith(workspacePreviewMode: v)),
          ),
          KitSettingsPair(
            first: KitSettingsSlider(
              label: context.tr('Hover delay'),
              value: s.workspacePreviewDelayMs.toDouble(),
              min: BarMetric.workspacePreviewDelayMsMin.toDouble(),
              max: BarMetric.workspacePreviewDelayMsMax.toDouble(),
              step: 20,
              enabled: shown && s.workspacePreview,
              text: (v) => context.tr('{} ms', v.round()),
              onChanged: (v) =>
                  save((s) => s.copyWith(workspacePreviewDelayMs: v.round())),
            ),
            second: KitSettingsSlider(
              label: context.tr('Leave grace'),
              value: s.workspacePreviewLeaveGraceMs.toDouble(),
              min: BarMetric.workspacePreviewLeaveGraceMsMin.toDouble(),
              max: BarMetric.workspacePreviewLeaveGraceMsMax.toDouble(),
              step: 10,
              enabled:
                  shown && s.workspacePreview && s.workspacePreviewHoverClose,
              text: (v) => context.tr('{} ms', v.round()),
              onChanged: (v) => save(
                (s) => s.copyWith(workspacePreviewLeaveGraceMs: v.round()),
              ),
            ),
          ),
          KitSettingsToggle(
            label: context.tr('Close preview when pointer leaves'),
            value: s.workspacePreviewHoverClose,
            enabled: shown && s.workspacePreview,
            onChanged: (v) =>
                save((s) => s.copyWith(workspacePreviewHoverClose: v)),
          ),
        ],
      ),
      KitSettingsSection(
        title: context.tr('Workspace Names'),
        note: context.tr(
          'Optional custom labels shown on workspace pills, tooltips and overview cards.',
        ),
        onReset: s.workspaceNames.isNotEmpty
            ? () => save(
                (s) => s.copyWith(workspaceNames: const <int, String>{}),
              )
            : null,
        children: <Widget>[
          for (var index = 1; index <= nameSlots; index++)
            _InlineTextSettingRow(
              label: context.tr('Desktop {}', index),
              hint: WorkspaceNames.formatIndex(
                index,
                s.workspaceIndicatorStyle == WorkspaceLabelStyle.dots
                    ? WorkspaceLabelStyle.numbers
                    : s.workspaceIndicatorStyle,
              ),
              value: s.workspaceName(index) ?? '',
              maxLength: 24,
              onChanged: (val) =>
                  save((s) => s.withWorkspaceName(index, val)),
            ),
        ],
      ),
      KitSettingsSection(
        title: context.tr('Overview'),
        resetLabel: overviewModified ? context.tr('Reset') : null,
        onReset: overviewModified
            ? () => save(
                (s) => s.copyWith(
                  overviewShowMinimised: true,
                  overviewShowWallpaper: true,
                  overviewCloseOnSwitch: true,
                  overviewMiddleClickCloses: true,
                  overviewLiveCurrentWorkspace: true,
                  overviewLiveOtherWorkspaces: true,
                  overviewLiveLimit: BarMetric.overviewLiveLimit,
                  overviewShowWindowTitles: BarOverviewWindowTitles.hover,
                  overviewCardSize: BarOverviewCardSize.standard,
                  overviewCardWidth: 300,
                ),
              )
            : null,
        children: <Widget>[
          KitSettingsToggle(
            label: context.tr('Show minimised windows'),
            value: s.overviewShowMinimised,
            onChanged: (v) =>
                save((s) => s.copyWith(overviewShowMinimised: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Show wallpaper backdrop'),
            value: s.overviewShowWallpaper,
            onChanged: (v) =>
                save((s) => s.copyWith(overviewShowWallpaper: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Close overview on switch'),
            value: s.overviewCloseOnSwitch,
            onChanged: (v) =>
                save((s) => s.copyWith(overviewCloseOnSwitch: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Middle-click a thumbnail to close window'),
            value: s.overviewMiddleClickCloses,
            onChanged: (v) =>
                save((s) => s.copyWith(overviewMiddleClickCloses: v)),
          ),
          KitSettingsSegmentedRow<BarOverviewWindowTitles>(
            label: context.tr('Window titles'),
            value: s.overviewShowWindowTitles,
            options: <KitSegmentOption<BarOverviewWindowTitles>>[
              KitSegmentOption<BarOverviewWindowTitles>(
                value: BarOverviewWindowTitles.hover,
                label: context.tr('Hover'),
              ),
              KitSegmentOption<BarOverviewWindowTitles>(
                value: BarOverviewWindowTitles.always,
                label: context.tr('Always'),
              ),
              KitSegmentOption<BarOverviewWindowTitles>(
                value: BarOverviewWindowTitles.never,
                label: context.tr('Never'),
              ),
            ],
            onChanged: (v) =>
                save((s) => s.copyWith(overviewShowWindowTitles: v)),
          ),
          KitSettingsSegmentedRow<BarOverviewCardSize>(
            label: context.tr('Card density'),
            value: s.overviewCardSize,
            options: <KitSegmentOption<BarOverviewCardSize>>[
              KitSegmentOption<BarOverviewCardSize>(
                value: BarOverviewCardSize.compact,
                label: context.tr('Compact'),
              ),
              KitSegmentOption<BarOverviewCardSize>(
                value: BarOverviewCardSize.standard,
                label: context.tr('Standard'),
              ),
              KitSegmentOption<BarOverviewCardSize>(
                value: BarOverviewCardSize.large,
                label: context.tr('Large'),
              ),
            ],
            onChanged: (v) => save((s) => s.copyWith(overviewCardSize: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Live preview for current desktop'),
            value: s.overviewLiveCurrentWorkspace,
            onChanged: (v) =>
                save((s) => s.copyWith(overviewLiveCurrentWorkspace: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Live thumbnails on other desktops'),
            value: s.overviewLiveOtherWorkspaces,
            onChanged: (v) =>
                save((s) => s.copyWith(overviewLiveOtherWorkspaces: v)),
          ),
          KitSettingsRow(
            label: context.tr('Live thumbnails per desktop'),
            onReset: s.overviewLiveLimit != BarMetric.overviewLiveLimit
                ? () => save(
                    (s) => s.copyWith(
                      overviewLiveLimit: BarMetric.overviewLiveLimit,
                    ),
                  )
                : null,
            trailing: KitSettingsStepper(
              value: s.overviewLiveLimit,
              min: BarMetric.overviewLiveLimitMin,
              max: BarMetric.overviewLiveLimitMax,
              onChanged: (v) => save((s) => s.copyWith(overviewLiveLimit: v)),
            ),
          ),
          KitSettingsSlider(
            label: context.tr('Overview card size'),
            value: s.overviewCardWidth,
            min: 200,
            max: 420,
            step: 10,
            text: (v) => '${v.round()} px',
            resetLabel: context.tr('Reset'),
            onReset: s.overviewCardWidth != 300
                ? () => save((s) => s.copyWith(overviewCardWidth: 300))
                : null,
            onChanged: (v) => save((s) => s.copyWith(overviewCardWidth: v)),
          ),
        ],
      ),
      KitSettingsSection(
        title: context.tr('System'),
        children: <Widget>[
          KitSettingsToggle(
            label: context.tr('Use workspaces'),
            value: layout.workspacesEnabled,
            onChanged: shell.setWorkspacesEnabled,
          ),
          KitSettingsRow(
            label: context.tr('Number of desktops'),
            enabled: layout.workspacesEnabled,
            note: layout.workspacesEnabled
                ? null
                : context.tr('Enable “Use workspaces” first.'),
            trailing: KitSettingsStepper(
              value: layout.workspaceCount,
              min: minimumWorkspaceCount,
              max: maximumWorkspaceCount,
              onChanged: (v) => shell.setWorkspaceCount(v.toDouble()),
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

  static bool _shown(BarSettings s, String id) => switch (id) {
    'tray' => s.showTray,
    'wifi' => s.showWifi,
    'bluetooth' => s.showBluetooth,
    'volume' => s.showVolume,
    'battery' => s.showBattery,
    'keyboard' => s.showKeyboard,
    'search' => s.showSearch,
    'clipboard' => s.showClipboard,
    'notifications' => s.showNotifications,
    'controlcenter' => s.showControlCenter,
    _ => s.showSettingsButton,
  };

  static BarSettings _show(BarSettings s, String id, bool v) => switch (id) {
    'tray' => s.copyWith(showTray: v),
    'wifi' => s.copyWith(showWifi: v),
    'bluetooth' => s.copyWith(showBluetooth: v),
    'volume' => s.copyWith(showVolume: v),
    'battery' => s.copyWith(showBattery: v),
    'keyboard' => s.copyWith(showKeyboard: v),
    'search' => s.copyWith(showSearch: v),
    'clipboard' => s.copyWith(showClipboard: v),
    'notifications' => s.copyWith(showNotifications: v),
    'controlcenter' => s.copyWith(showControlCenter: v),
    _ => s.copyWith(showSettingsButton: v),
  };

  static const List<(String, String, IconData)> _collapsibleStatusCatalog =
      <(String, String, IconData)>[
        ('status.wifi', 'Wi-Fi', BarIcons.wifi),
        ('status.bluetooth', 'Bluetooth', BarIcons.bluetooth),
        ('status.battery', 'Battery', BarIcons.batteryFull),
        ('status.volume', 'Sound', BarIcons.speaker3Fill),
        ('status.caffeine', 'Caffeine', Icons.coffee_rounded),
        ('status.clipboard', 'Clipboard History', BarIcons.clipboard),
        ('status.vitals', 'System Vitals', BarIcons.cpu),
        ('status.media', 'Now Playing', BarIcons.playFill),
        ('status.mic', 'Microphone', Icons.mic_rounded),
        ('status.keyboard', 'Keyboard layout', BarIcons.globe),
        ('status.bell', 'Notifications', BarIcons.bellFill),
        ('status.privacy', 'Privacy', BarIcons.eyeSlash),
      ];

  Widget _buildTrayTierOrderSection(
    BuildContext context, {
    required BarSettings s,
    required _Save save,
    required ShellServices? services,
    required List<String> trayIds,
  }) {
    final liveByKey = <String, String>{};
    final liveKeys = <String>[];
    for (final id in trayIds) {
      final key = trayNames.of(id).key;
      if (!liveByKey.containsKey(key)) {
        liveByKey[key] = id;
        liveKeys.add(key);
      }
    }
    final builtinByKey = <String, (String, IconData)>{
      for (final (key, label, icon) in _collapsibleStatusCatalog)
        key: (label, icon),
    };
    final offlineSniKeys = <String>[
      for (final key in <String>{
        ...s.trayShown,
        ...s.trayHidden,
        ...s.trayAlwaysHidden,
        ...s.trayNever,
        ...s.trayOrder,
      })
        if (!key.startsWith('status.') && !liveByKey.containsKey(key)) key,
    ];
    final availableKeys = <String>[
      ...liveKeys,
      for (final item in _collapsibleStatusCatalog) item.$1,
      ...offlineSniKeys,
    ];
    final availableSet = availableKeys.toSet();
    final orderedKeys = <String>[];
    final emitted = <String>{};
    for (final raw in s.trayOrder) {
      if (availableSet.contains(raw) && emitted.add(raw)) {
        orderedKeys.add(raw);
      }
    }
    for (final key in availableKeys) {
      if (emitted.add(key)) orderedKeys.add(key);
    }

    final part = s.partitionTrayItems(
      availableKeys,
      usageCounts: trayUsage.counts,
    );
    final shownSet = s.trayShown;
    final hiddenSet = s.trayHidden.toSet();
    final alwaysHiddenSet = s.trayAlwaysHidden;
    final neverSet = s.trayNever.toSet();
    final hasRules =
        shownSet.isNotEmpty ||
        hiddenSet.isNotEmpty ||
        alwaysHiddenSet.isNotEmpty ||
        neverSet.isNotEmpty ||
        s.trayOrder.isNotEmpty;

    String labelForKey(String key) {
      final liveId = liveByKey[key];
      if (liveId != null) return trayNames.of(liveId).title;
      final builtin = builtinByKey[key];
      if (builtin != null) return context.tr(builtin.$1);
      return key;
    }

    final combinedLaneKeys = <String>[
      ...part.alwaysHidden,
      ...part.hidden,
      ...part.shown,
      ...part.never,
    ];

    void dropIntoSection(
      String draggedKey,
      TrayItemTier targetTier, {
      String? beforeKey,
    }) {
      final canonical = canonicalTrayItemKey(draggedKey);
      if (isTrayNonCollapsibleKey(canonical) &&
          targetTier != TrayItemTier.shown &&
          targetTier != TrayItemTier.auto) {
        return;
      }
      final laneList = switch (targetTier) {
        TrayItemTier.alwaysHidden => part.alwaysHidden,
        TrayItemTier.hidden => part.hidden,
        TrayItemTier.shown => part.shown,
        _ => part.shown,
      };
      var targetCombinedIndex = switch (targetTier) {
        TrayItemTier.alwaysHidden => 0,
        TrayItemTier.hidden => part.alwaysHidden.length,
        _ => part.alwaysHidden.length + part.hidden.length,
      };
      if (beforeKey != null) {
        final idxInLane = laneList.indexOf(beforeKey);
        if (idxInLane >= 0) {
          targetCombinedIndex += idxInLane;
        } else {
          targetCombinedIndex += laneList.length;
        }
      } else {
        targetCombinedIndex += laneList.length;
      }
      final effectiveTier =
          !s.trayEnableAlwaysHidden && targetTier == TrayItemTier.alwaysHidden
          ? TrayItemTier.hidden
          : targetTier;
      save(
        (cur) => cur.withTrayRulesUpdate(
          reorderTrayItem(
            key: canonical,
            targetIndex: targetCombinedIndex,
            targetTier: effectiveTier,
            currentKeys: combinedLaneKeys,
            order: cur.trayOrder,
            shown: cur.trayShown,
            hidden: cur.trayHidden.toSet(),
            alwaysHidden: cur.trayAlwaysHidden,
            never: cur.trayNever.toSet(),
          ),
        ),
      );
    }

    final filterQuery = _trayFilter.trim().toLowerCase();
    List<String> applyFilter(List<String> keys) => filterQuery.isEmpty
        ? keys
        : keys
              .where(
                (k) =>
                    labelForKey(k).toLowerCase().contains(filterQuery) ||
                    k.toLowerCase().contains(filterQuery),
              )
              .toList(growable: false);

    Widget buildIconForKey(String key, bool enabled) {
      final liveId = liveByKey[key];
      final builtin = builtinByKey[key];
      if (liveId != null && services != null) {
        return IgnorePointer(
          child: SizedBox(
            width: 16,
            height: 16,
            child: Center(
              child: services.buildSystemTray(
                context,
                horizontal: true,
                itemIds: <String>[liveId],
              ),
            ),
          ),
        );
      }
      if (builtin != null) {
        return BarGlyph(
          builtin.$2,
          size: 14,
          color: context.shellTheme.colors.textPrimary,
        );
      }
      return Icon(
        Icons.extension_outlined,
        size: 14,
        color: context.shellTheme.colors.textTertiary,
      );
    }

    Widget buildChip(
      String key,
      TrayItemTier laneTier, {
      bool isOffline = false,
      bool isNever = false,
    }) {
      final builtin = builtinByKey[key];
      final enabled = builtin != null ? s.trayCollapseBuiltinStatus : s.showTray;
      final label = labelForKey(key);
      final configuredTier = effectiveTrayItemTier(
        key,
        shownPins: shownSet,
        hiddenSet: hiddenSet,
        alwaysHiddenSet: alwaysHiddenSet,
        neverSet: neverSet,
      );
      final isAuto = configuredTier == TrayItemTier.auto;
      final theme = context.shellTheme;
      final style = KitStyle.of(context);
      final accent = style.accent(theme);
      final ink = theme.colors.textPrimary;

      Widget pill = Builder(
        builder: (chipCtx) => GestureDetector(
          onTapUp: !enabled
              ? null
              : (d) {
                  if (isNever) {
                    save((cur) => cur.withTrayItemTier(key, TrayItemTier.auto));
                  } else {
                    showTrayItemTierMenu(
                      context: chipCtx,
                      ref: ref,
                      key: key,
                      title: label,
                      settings: s,
                      globalPosition: d.globalPosition,
                    );
                  }
                },
          onSecondaryTapUp: !enabled
              ? null
              : (d) => showTrayItemTierMenu(
                  context: chipCtx,
                  ref: ref,
                  key: key,
                  title: label,
                  settings: s,
                  globalPosition: d.globalPosition,
                ),
          child: AnimatedOpacity(
            duration: KitMotion.duration(context, KitMotion.fill),
            opacity: enabled ? 1.0 : 0.42,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: ink.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(style.corner(8)),
                border: Border.all(
                  color: ink.withValues(alpha: 0.12),
                  width: 0.75,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  buildIconForKey(key, enabled),
                  const SizedBox(width: 6),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 130),
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KitSettingsType.caption(
                        context,
                        color: theme.colors.textPrimary,
                      ).copyWith(fontWeight: FontWeight.w500),
                    ),
                  ),
                  if (isAuto && !isNever) ...<Widget>[
                    const SizedBox(width: 5),
                    Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.7),
                        borderRadius: style.disc(5),
                      ),
                    ),
                  ] else if (isOffline) ...<Widget>[
                    const SizedBox(width: 4),
                    Icon(
                      Icons.circle_outlined,
                      size: 8,
                      color: theme.colors.textTertiary,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );

      if (!enabled || isNever) return pill;

      return DragTarget<String>(
        onWillAcceptWithDetails: (details) => details.data != key,
        onAcceptWithDetails: (details) =>
            dropIntoSection(details.data, laneTier, beforeKey: key),
        builder: (context, candidate, _) => Draggable<String>(
          data: key,
          feedback: Material(
            color: Colors.transparent,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: theme.panelColor(theme.colors.surfaceContainer),
                borderRadius: BorderRadius.circular(style.corner(8)),
                border: Border.all(color: accent.withValues(alpha: 0.7)),
                boxShadow: const <BoxShadow>[
                  BoxShadow(
                    color: Color(0x28000000),
                    blurRadius: 8,
                    offset: Offset(0, 3),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  buildIconForKey(key, true),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: KitSettingsType.caption(
                      context,
                      color: theme.colors.textPrimary,
                    ).copyWith(fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ),
          childWhenDragging: Opacity(opacity: 0.3, child: pill),
          child: DecoratedBox(
            decoration: candidate.isNotEmpty
                ? BoxDecoration(
                    borderRadius: BorderRadius.circular(style.corner(8)),
                    border: Border(left: BorderSide(color: accent, width: 2)),
                  )
                : const BoxDecoration(),
            child: pill,
          ),
        ),
      );
    }

    Widget buildLane({
      required String title,
      required TrayItemTier tier,
      required List<String> rawKeys,
      bool collapsibleStatusOnly = false,
    }) {
      final filteredKeys = applyFilter(rawKeys);
      final theme = context.shellTheme;
      final style = KitStyle.of(context);
      final accent = style.accent(theme);
      final ink = theme.colors.textPrimary;

      return Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Text(
                  title,
                  style: KitSettingsType.rowLabel(context),
                ),
                const SizedBox(width: 6),
                Text(
                  '${rawKeys.length}',
                  style: KitSettingsType.caption(context),
                ),
                const Spacer(),
                if (rawKeys.length >= 2)
                  Pressable(
                    onTap: () {
                      final sorted = sortTraySectionAlphabetically(
                        sectionKeys: rawKeys,
                        order: s.trayOrder,
                        allKnownKeys: availableKeys,
                        labelForKey: labelForKey,
                      );
                      save((cur) => cur.withTrayOrder(sorted));
                    },
                    scale: 0.96,
                    child: Text(
                      context.tr('Sort A→Z'),
                      style: KitSettingsType.caption(
                        context,
                        color: accent,
                      ).copyWith(fontWeight: FontWeight.w500),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            DragTarget<String>(
              onWillAcceptWithDetails: (details) => true,
              onAcceptWithDetails: (details) =>
                  dropIntoSection(details.data, tier),
              builder: (context, candidates, _) => AnimatedContainer(
                duration: KitMotion.duration(context, KitMotion.fill),
                constraints: const BoxConstraints(minHeight: 42),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: candidates.isNotEmpty
                      ? accent.withValues(alpha: 0.08)
                      : ink.withValues(alpha: 0.04),
                  borderRadius: BorderRadius.circular(style.corner(10)),
                  border: Border.all(
                    color: candidates.isNotEmpty
                        ? accent.withValues(alpha: 0.55)
                        : ink.withValues(alpha: 0.09),
                    width: candidates.isNotEmpty ? 1.2 : 0.75,
                  ),
                ),
                child: filteredKeys.isEmpty
                    ? Center(
                        child: Text(
                          filterQuery.isNotEmpty
                              ? context.tr('No matching items')
                              : context.tr('Drag icons here'),
                          style: KitSettingsType.caption(context),
                        ),
                      )
                    : Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: <Widget>[
                          for (final k in filteredKeys)
                            buildChip(
                              k,
                              tier,
                              isOffline:
                                  liveByKey[k] == null &&
                                  builtinByKey[k] == null,
                            ),
                        ],
                      ),
              ),
            ),
          ],
        ),
      );
    }

    final neverFiltered = applyFilter(part.never);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;

    return KitSettingsSection(
      title: context.tr('Selective Item Tiers & Order'),
      note: context.tr(
        'Drag icons between bars to change visibility or reorder them; click any icon chip to pick Auto, Shown, Hidden, Always Hidden, or Never.',
      ),
      resetLabel: hasRules ? context.tr('Reset') : null,
      onReset: hasRules
          ? () => save(
              (cur) => cur.copyWith(
                trayShown: const <String>{},
                trayHidden: const <String>[],
                trayAlwaysHidden: const <String>{},
                trayNever: const <String>[],
                trayOrder: const <String>[],
              ),
            )
          : null,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
          child: Container(
            height: 32,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: ink.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(style.corner(9)),
              border: Border.all(
                color: ink.withValues(alpha: 0.10),
                width: 0.75,
              ),
            ),
            child: Row(
              children: <Widget>[
                BarGlyph(
                  BarIcons.search,
                  size: 13,
                  color: theme.colors.textSecondary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Material(
                    color: Colors.transparent,
                    child: TextField(
                      controller: _trayFilterCtrl,
                      style: KitSettingsType.rowLabel(context),
                      decoration: InputDecoration(
                        isDense: true,
                        border: InputBorder.none,
                        hintText: context.tr('Filter icons…'),
                        hintStyle: KitSettingsType.caption(context),
                        contentPadding: EdgeInsets.zero,
                      ),
                      onChanged: (val) => setState(() => _trayFilter = val),
                    ),
                  ),
                ),
                if (_trayFilter.isNotEmpty)
                  GestureDetector(
                    onTap: () => setState(() {
                      _trayFilterCtrl.clear();
                      _trayFilter = '';
                    }),
                    child: Icon(
                      Icons.close_rounded,
                      size: 14,
                      color: theme.colors.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
        ),
        buildLane(
          title: context.tr('Shown'),
          tier: TrayItemTier.shown,
          rawKeys: part.shown,
        ),
        buildLane(
          title: context.tr('Hidden'),
          tier: TrayItemTier.hidden,
          rawKeys: part.hidden,
        ),
        if (s.trayEnableAlwaysHidden)
          buildLane(
            title: context.tr('Always Hidden'),
            tier: TrayItemTier.alwaysHidden,
            rawKeys: part.alwaysHidden,
          ),
        if (neverFiltered.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  '${context.tr('Hidden completely')} (${part.never.length})',
                  style: KitSettingsType.note(context),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    for (final k in neverFiltered)
                      buildChip(
                        k,
                        TrayItemTier.never,
                        isOffline:
                            liveByKey[k] == null && builtinByKey[k] == null,
                        isNever: true,
                      ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }

  List<Widget> _itemsAndClock(BuildContext context, BarSettings s, _Save save) {
    final services = widget.services;
    final trayIds = services == null
        ? const <String>[]
        : ref.watch(services.trayItemIds);
    trayNames.resolve(trayIds);

    final order = <String>[
      ...<String>{...s.statusOrder, ..._statusItems.keys},
    ].where(_statusItems.containsKey).toList();
    final foldingActive =
        s.collapseItems ||
        s.trayHidden.isNotEmpty ||
        s.trayAlwaysHidden.isNotEmpty ||
        s.trayAutoHideByFreq ||
        s.trayCollapseBuiltinStatus;
    final trayCollapseModified =
        s.collapseItems ||
        s.trayFold != BarTrayFold.inline ||
        s.collapseAutoSeconds != 15 ||
        s.trayAutoHideByFreq ||
        s.trayAutoHideThreshold != 3 ||
        s.trayShowDivider ||
        s.trayHighlightHidden ||
        s.trayInlineHoverExpand ||
        !s.trayExpandOnScroll ||
        !s.trayAutoRehideOnOutsideClick ||
        s.trayCollapseBuiltinStatus ||
        !s.trayEnableAlwaysHidden ||
        s.trayDragModifier != BarTrayDragModifier.alt ||
        !s.trayShowAllOnDrag ||
        !s.trayModClickAlwaysHidden ||
        !s.trayDoubleClickAlwaysHidden ||
        s.trayHoverDelayMs != 150 ||
        s.trayDividerStyle != BarTrayDividerStyle.chevron ||
        s.trayRehideStrategy != BarTrayRehideStrategy.smart ||
        s.trayTempShowSeconds != 8 ||
        s.trayFloatingLocation != BarTrayFloatingLocation.dynamic ||
        s.trayItemSpacingOffset != 0 ||
        s.trayHideAppMenusWhenCrowded ||
        s.traySurfaceAttentionItems;
    const vitalsCatalog = <(String, String)>[
      ('cpu', 'CPU'),
      ('ram', 'Memory'),
      ('gpu', 'GPU'),
      ('temp', 'Temperature'),
      ('net', 'Network'),
    ];
    return <Widget>[
      KitSettingsSection(
        title: context.tr('Left side'),
        children: <Widget>[
          KitSettingsToggle(
            label: context.tr('System menu'),
            value: s.hasPart(BarPart.system),
            onChanged: (v) => save((s) => s.withPart(BarPart.system, v)),
          ),
          KitSettingsToggle(
            label: context.tr('Application name'),
            value: s.hasPart(BarPart.app),
            onChanged: (v) => save((s) => s.withPart(BarPart.app, v)),
          ),
          KitSettingsToggle(
            label: context.tr('Show app icon beside application name'),
            value: s.barShowAppIcon,
            enabled: s.hasPart(BarPart.app),
            onReset: s.barShowAppIcon
                ? () => save((s) => s.copyWith(barShowAppIcon: false))
                : null,
            onChanged: (v) => save((s) => s.copyWith(barShowAppIcon: v)),
          ),
        ],
      ),
      KitSettingsSection(
        title: context.tr('System Menu'),
        note: context.tr(
          'Optional shortcut rows inside the top-left System Menu.',
        ),
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        context.tr('System Menu icon'),
                        style: KitSettingsType.rowLabel(context),
                      ),
                    ),
                    if (s.systemMenuIcon != 'auto' ||
                        s.systemMenuIconPath.isNotEmpty)
                      Pressable(
                        onTap: () => save(
                          (s) => s.copyWith(
                            systemMenuIcon: 'auto',
                            systemMenuIconPath: '',
                          ),
                        ),
                        scale: 0.96,
                        child: Text(
                          context.tr('Reset'),
                          style: KitSettingsType.caption(
                            context,
                            color: KitStyle.of(context).accent(
                              context.shellTheme,
                            ),
                          ).copyWith(fontWeight: FontWeight.w500),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    for (final item in systemMenuIconCatalog)
                      _SystemIconChoiceChip(
                        meta: item,
                        selected:
                            s.systemMenuIconPath.isEmpty &&
                            s.systemMenuIcon == item.id,
                        colorful: s.systemMenuIconColorful,
                        onTap: () => save(
                          (s) => s.copyWith(
                            systemMenuIcon: item.id,
                            systemMenuIconPath: '',
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          _AboutImagePickerRow(
            label: context.tr('Custom system menu icon'),
            hint: context.tr(
              'Optional PNG/JPEG/WebP path (overrides built-in icon)',
            ),
            path: s.systemMenuIconPath,
            onChanged: (path) =>
                save((s) => s.copyWith(systemMenuIconPath: path)),
          ),
          KitSettingsToggle(
            label: context.tr('Colorful system menu icon'),
            note: context.tr(
              'Use brand or multi-color styling instead of matching the bar text color.',
            ),
            value: s.systemMenuIconColorful,
            onReset: s.systemMenuIconColorful
                ? () => save((s) => s.copyWith(systemMenuIconColorful: false))
                : null,
            onChanged: (v) =>
                save((s) => s.copyWith(systemMenuIconColorful: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Show Shell Settings…'),
            value: s.systemMenuShowShellSettings,
            onReset: !s.systemMenuShowShellSettings
                ? () => save(
                    (s) => s.copyWith(systemMenuShowShellSettings: true),
                  )
                : null,
            onChanged: (v) =>
                save((s) => s.copyWith(systemMenuShowShellSettings: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Show Change Wallpaper…'),
            value: s.systemMenuShowWallpaper,
            onReset: s.systemMenuShowWallpaper
                ? () => save((s) => s.copyWith(systemMenuShowWallpaper: false))
                : null,
            onChanged: (v) =>
                save((s) => s.copyWith(systemMenuShowWallpaper: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Show Caffeine'),
            value: s.systemMenuShowCaffeine,
            onReset: s.systemMenuShowCaffeine
                ? () => save((s) => s.copyWith(systemMenuShowCaffeine: false))
                : null,
            onChanged: (v) =>
                save((s) => s.copyWith(systemMenuShowCaffeine: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Show Shortcuts Cheat Sheet'),
            value: s.systemMenuShowShortcuts,
            onReset: s.systemMenuShowShortcuts
                ? () => save((s) => s.copyWith(systemMenuShowShortcuts: false))
                : null,
            onChanged: (v) =>
                save((s) => s.copyWith(systemMenuShowShortcuts: v)),
          ),
        ],
      ),
      KitSettingsSection(
        title: context.tr('About This System'),
        note: context.tr(
          'Use a photo of your hardware or a custom illustration, and choose which Fastfetch fields appear.',
        ),
        children: <Widget>[
          _AboutImagePickerRow(
            path: s.aboutImagePath,
            onChanged: (path) => save((s) => s.copyWith(aboutImagePath: path)),
          ),
          KitSettingsSegmentedRow<String>(
            label: context.tr('Image fit'),
            value: s.aboutImageFit,
            onReset: s.aboutImageFit != 'contain'
                ? () => save((s) => s.copyWith(aboutImageFit: 'contain'))
                : null,
            options: <KitSegmentOption<String>>[
              KitSegmentOption<String>(
                value: 'contain',
                label: context.tr('Contain'),
              ),
              KitSegmentOption<String>(
                value: 'cover',
                label: context.tr('Cover'),
              ),
            ],
            onChanged: (v) => save((s) => s.copyWith(aboutImageFit: v)),
          ),
          KitSettingsPair(
            first: KitSettingsSlider(
              label: context.tr('Image height'),
              value: s.aboutImageHeight,
              min: BarMetric.aboutImageHeightMin,
              max: BarMetric.aboutImageHeightMax,
              step: 4,
              text: (v) => '${v.round()} px',
              onReset: (s.aboutImageHeight - BarMetric.aboutImageHeight).abs() > 1
                  ? () => save(
                      (s) => s.copyWith(
                        aboutImageHeight: BarMetric.aboutImageHeight,
                      ),
                    )
                  : null,
              onChanged: (v) => save((s) => s.copyWith(aboutImageHeight: v)),
            ),
            second: KitSettingsSlider(
              label: context.tr('Corner radius'),
              value: s.aboutImageRadius,
              min: BarMetric.aboutImageRadiusMin,
              max: BarMetric.aboutImageRadiusMax,
              step: 2,
              text: (v) => '${v.round()} px',
              onReset: (s.aboutImageRadius - BarMetric.aboutImageRadius).abs() > 1
                  ? () => save(
                      (s) => s.copyWith(
                        aboutImageRadius: BarMetric.aboutImageRadius,
                      ),
                    )
                  : null,
              onChanged: (v) => save((s) => s.copyWith(aboutImageRadius: v)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        context.tr('Displayed fields'),
                        style: KitSettingsType.rowLabel(context),
                      ),
                    ),
                    if (s.aboutFields.join(',') !=
                        defaultAboutFields.join(','))
                      Pressable(
                        onTap: () => save(
                          (s) => s.copyWith(aboutFields: defaultAboutFields),
                        ),
                        scale: 0.96,
                        child: Text(
                          context.tr('Reset'),
                          style: KitSettingsType.caption(
                            context,
                            color: KitStyle.of(context).accent(
                              context.shellTheme,
                            ),
                          ).copyWith(fontWeight: FontWeight.w500),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    for (final (id, label) in const <(String, String)>[
                      ('chip', 'Chip'),
                      ('gpu', 'Graphics'),
                      ('memory', 'Memory'),
                      ('disk', 'Disk'),
                      ('display', 'Display'),
                      ('os', 'OS'),
                      ('kernel', 'Kernel'),
                      ('host', 'Host'),
                      ('uptime', 'Uptime'),
                      ('shell', 'Shell'),
                    ])
                      KitSettingsChip(
                        label: context.tr(label),
                        selected: s.aboutFields.contains(id),
                        onTap: () {
                          final on = s.aboutFields.contains(id);
                          if (on && s.aboutFields.length <= 1) return;
                          final nextSet = s.aboutFields.toSet();
                          if (on) {
                            nextSet.remove(id);
                          } else {
                            nextSet.add(id);
                          }
                          const allOrder = <String>[
                            'chip',
                            'gpu',
                            'memory',
                            'disk',
                            'display',
                            'os',
                            'kernel',
                            'host',
                            'uptime',
                            'shell',
                          ];
                          final ordered = <String>[
                            for (final f in allOrder)
                              if (nextSet.contains(f)) f,
                          ];
                          save((s) => s.copyWith(aboutFields: ordered));
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      KitSettingsSection(
        title: context.tr('Window Title & Vitals'),
        children: <Widget>[
          KitSettingsToggle(
            label: context.tr('Show app icon in window title'),
            value: s.windowTitleShowIcon,
            onReset: !s.windowTitleShowIcon
                ? () => save((s) => s.copyWith(windowTitleShowIcon: true))
                : null,
            onChanged: (v) => save((s) => s.copyWith(windowTitleShowIcon: v)),
          ),
          KitSettingsSlider(
            label: context.tr('Window title max width'),
            value: s.windowTitleMaxWidth,
            min: BarMetric.windowTitleMaxWidthMin,
            max: BarMetric.windowTitleMaxWidthMax,
            step: 10,
            text: (v) => '${v.round()} px',
            onReset: s.windowTitleMaxWidth != BarMetric.windowTitleMaxWidth
                ? () => save(
                    (s) => s.copyWith(
                      windowTitleMaxWidth: BarMetric.windowTitleMaxWidth,
                    ),
                  )
                : null,
            onChanged: (v) => save((s) => s.copyWith(windowTitleMaxWidth: v)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        context.tr('Vitals metrics'),
                        style: KitSettingsType.rowLabel(context),
                      ),
                    ),
                    if (s.vitalsMetrics.join(',') !=
                        defaultVitalsMetrics.join(','))
                      Pressable(
                        onTap: () => save(
                          (s) => s.copyWith(vitalsMetrics: defaultVitalsMetrics),
                        ),
                        scale: 0.96,
                        child: Text(
                          context.tr('Reset'),
                          style: KitSettingsType.caption(
                            context,
                            color: KitStyle.of(context).accent(
                              context.shellTheme,
                            ),
                          ).copyWith(fontWeight: FontWeight.w500),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    for (final (id, label) in vitalsCatalog)
                      KitSettingsChip(
                        label: context.tr(label),
                        selected: s.vitalsMetrics.contains(id),
                        onTap: () {
                          final on = s.vitalsMetrics.contains(id);
                          if (on && s.vitalsMetrics.length <= 1) return;
                          final nextSet = s.vitalsMetrics.toSet();
                          if (on) {
                            nextSet.remove(id);
                          } else {
                            nextSet.add(id);
                          }
                          final ordered = <String>[
                            for (final item in vitalsCatalog)
                              if (nextSet.contains(item.$1)) item.$1,
                          ];
                          save((s) => s.copyWith(vitalsMetrics: ordered));
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
          KitSettingsToggle(
            label: context.tr('Show icons in vitals pill'),
            value: s.vitalsShowIcons,
            onReset: !s.vitalsShowIcons
                ? () => save((s) => s.copyWith(vitalsShowIcons: true))
                : null,
            onChanged: (v) => save((s) => s.copyWith(vitalsShowIcons: v)),
          ),
        ],
      ),
      KitSettingsSection(
        title: context.tr('Right side'),
        note: context.tr(
          'Drag the handle to change the order in the menu bar.',
        ),
        children: <Widget>[
          _OrderList(
            ids: order,
            onReorder: (ids) => save((s) => s.copyWith(statusOrder: ids)),
            rowBuilder: (id) => (
              icon: _statusItems[id]!.$2,
              label: context.tr(_statusItems[id]!.$1),
              value: _shown(s, id),
              onChanged: (v) => save((s) => _show(s, id, v)),
            ),
          ),
        ],
      ),
      KitSettingsSection(
        title: context.tr('Clock & Notifications'),
        note: context.tr(
          'Widgets are arranged from the Edit Widgets button at the bottom of the column; Control Centre has its own Edit Controls button.',
        ),
        children: <Widget>[
          KitSettingsToggle(
            label: context.tr('24-hour clock'),
            value: s.clockFormat24h,
            onReset: !s.clockFormat24h
                ? () => save((s) => s.copyWith(clockFormat24h: true))
                : null,
            onChanged: (v) => save((s) => s.copyWith(clockFormat24h: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Show seconds'),
            value: s.clockShowSeconds,
            onReset: s.clockShowSeconds
                ? () => save((s) => s.copyWith(clockShowSeconds: false))
                : null,
            onChanged: (v) => save((s) => s.copyWith(clockShowSeconds: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Show the date'),
            value: s.clockShowDate,
            onReset: !s.clockShowDate
                ? () => save((s) => s.copyWith(clockShowDate: true))
                : null,
            onChanged: (v) => save((s) => s.copyWith(clockShowDate: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Show the day of the week'),
            value: s.clockShowWeekday,
            enabled: s.clockShowDate,
            note: s.clockShowDate
                ? null
                : context.tr('Turn on “Show the date” first.'),
            onReset: !s.clockShowWeekday
                ? () => save((s) => s.copyWith(clockShowWeekday: true))
                : null,
            onChanged: (v) => save((s) => s.copyWith(clockShowWeekday: v)),
          ),
          _InlineTextSettingRow(
            label: context.tr('Custom clock format'),
            note: context.tr(
              'Optional pattern (e.g. HH:mm:ss, EEE d MMM); leave blank for system format.',
            ),
            hint: 'HH:mm · EEE d MMM',
            value: s.clockCustomFormat ?? '',
            maxLength: 40,
            onChanged: (v) => save((s) => s.copyWith(clockCustomFormat: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Open notifications and widgets from the clock'),
            value: s.mergedNotificationCenter,
            onReset: !s.mergedNotificationCenter
                ? () => save((s) => s.copyWith(mergedNotificationCenter: true))
                : null,
            onChanged: (v) =>
                save((s) => s.copyWith(mergedNotificationCenter: v)),
          ),
          KitSettingsSegmentedRow<int>(
            label: context.tr('Notification Center widget columns'),
            value: s.ncWidgetColumns,
            onReset: s.ncWidgetColumns != BarMetric.ncWidgetColumns
                ? () => save(
                    (s) => s.copyWith(
                      ncWidgetColumns: BarMetric.ncWidgetColumns,
                    ),
                  )
                : null,
            options: <KitSegmentOption<int>>[
              for (
                var cols = BarMetric.ncWidgetColumnsMin;
                cols <= BarMetric.ncWidgetColumnsMax;
                cols++
              )
                KitSegmentOption<int>(value: cols, label: '$cols'),
            ],
            onChanged: (v) => save((s) => s.copyWith(ncWidgetColumns: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Show Do Not Disturb toggle in header'),
            value: s.ncShowDndToggle,
            onReset: !s.ncShowDndToggle
                ? () => save((s) => s.copyWith(ncShowDndToggle: true))
                : null,
            onChanged: (v) => save((s) => s.copyWith(ncShowDndToggle: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Show search and app filter bar in Notification Centre'),
            value: s.ncShowFilterBar,
            onReset: s.ncShowFilterBar
                ? () => save((s) => s.copyWith(ncShowFilterBar: false))
                : null,
            onChanged: (v) => save((s) => s.copyWith(ncShowFilterBar: v)),
          ),
          KitSettingsSegmentedRow<bool?>(
            label: context.tr('Control Centre power strip'),
            value: s.ccShowPowerRow,
            onReset: s.ccShowPowerRow != null
                ? () => save((s) => s.copyWith(ccShowPowerRow: null))
                : null,
            options: <KitSegmentOption<bool?>>[
              KitSegmentOption<bool?>(
                value: null,
                label: context.tr('Follow look'),
              ),
              KitSegmentOption<bool?>(
                value: true,
                label: context.tr('Shown'),
              ),
              KitSegmentOption<bool?>(
                value: false,
                label: context.tr('Hidden'),
              ),
            ],
            onChanged: (v) => save((s) => s.copyWith(ccShowPowerRow: v)),
          ),
          KitSettingsSegmentedRow<BarCcSliderReading>(
            label: context.tr('Slider percentage'),
            value: s.ccSliderReading,
            onReset: s.ccSliderReading != BarCcSliderReading.followLook
                ? () => save(
                    (s) => s.copyWith(
                      ccSliderReading: BarCcSliderReading.followLook,
                    ),
                  )
                : null,
            options: <KitSegmentOption<BarCcSliderReading>>[
              KitSegmentOption<BarCcSliderReading>(
                value: BarCcSliderReading.followLook,
                label: context.tr('Follow look'),
              ),
              KitSegmentOption<BarCcSliderReading>(
                value: BarCcSliderReading.whileDragging,
                label: context.tr('While dragging'),
              ),
              KitSegmentOption<BarCcSliderReading>(
                value: BarCcSliderReading.always,
                label: context.tr('Always'),
              ),
              KitSegmentOption<BarCcSliderReading>(
                value: BarCcSliderReading.hidden,
                label: context.tr('Hidden'),
              ),
            ],
            onChanged: (v) => save((s) => s.copyWith(ccSliderReading: v)),
          ),
          KitSettingsSegmentedRow<BarCcDetailLayout>(
            label: context.tr('Control Centre detail style'),
            value: s.ccDetailLayout,
            onReset: s.ccDetailLayout != BarCcDetailLayout.followLook
                ? () => save(
                    (s) => s.copyWith(
                      ccDetailLayout: BarCcDetailLayout.followLook,
                    ),
                  )
                : null,
            options: <KitSegmentOption<BarCcDetailLayout>>[
              KitSegmentOption<BarCcDetailLayout>(
                value: BarCcDetailLayout.followLook,
                label: context.tr('Follow look'),
              ),
              KitSegmentOption<BarCcDetailLayout>(
                value: BarCcDetailLayout.compactPopover,
                label: context.tr('Compact'),
              ),
              KitSegmentOption<BarCcDetailLayout>(
                value: BarCcDetailLayout.fullPanel,
                label: context.tr('Expanded'),
              ),
            ],
            onChanged: (v) => save((s) => s.copyWith(ccDetailLayout: v)),
          ),
          _motionChipRow<BarCcOpenMotion>(
            context,
            label: context.tr('Open animation'),
            value: s.ccOpenMotion,
            defaultValue: BarCcOpenMotion.dissolve,
            values: BarCcOpenMotion.values,
            labelFor: (motion) => switch (motion) {
              BarCcOpenMotion.dissolve => context.tr('Glass dissolve'),
              BarCcOpenMotion.softBloom => context.tr('Soft bloom'),
              BarCcOpenMotion.cascade => context.tr('Cascade'),
              BarCcOpenMotion.spring => context.tr('Spring'),
              BarCcOpenMotion.instant => context.tr('Instant'),
            },
            onSelected: (motion) => save((s) => s.copyWith(ccOpenMotion: motion)),
          ),
          _motionChipRow<BarPopoverMotion>(
            context,
            label: context.tr('Status popover animation'),
            value: s.popoverMotion,
            defaultValue: BarPopoverMotion.subtle,
            values: BarPopoverMotion.values,
            labelFor: (motion) => switch (motion) {
              BarPopoverMotion.subtle => context.tr('Subtle (macOS)'),
              BarPopoverMotion.softBloom => context.tr('Soft bloom'),
              BarPopoverMotion.spring => context.tr('Spring'),
              BarPopoverMotion.instant => context.tr('Instant'),
            },
            onSelected: (motion) => save((s) => s.copyWith(popoverMotion: motion)),
          ),
        ],
      ),
      _CustomTilesSection(settings: s, save: save),
      _QuickActionsCustomSection(settings: s, save: save),
      KitSettingsSection(
        title: context.tr('Tray & Menu Bar Collapse'),
        resetLabel: trayCollapseModified ? context.tr('Reset') : null,
        onReset: trayCollapseModified
            ? () => save(
                (s) => s.copyWith(
                  collapseItems: false,
                  trayFold: BarTrayFold.inline,
                  collapseAutoSeconds: 15,
                  trayAutoHideByFreq: false,
                  trayAutoHideThreshold: 3,
                  trayShowDivider: false,
                  trayHighlightHidden: false,
                  trayInlineHoverExpand: false,
                  trayExpandOnScroll: true,
                  trayAutoRehideOnOutsideClick: true,
                  trayCollapseBuiltinStatus: false,
                  trayEnableAlwaysHidden: true,
                  trayDragModifier: BarTrayDragModifier.alt,
                  trayShowAllOnDrag: true,
                  trayModClickAlwaysHidden: true,
                  trayDoubleClickAlwaysHidden: true,
                  trayHoverDelayMs: 150,
                  trayDividerStyle: BarTrayDividerStyle.chevron,
                  trayRehideStrategy: BarTrayRehideStrategy.smart,
                  trayTempShowSeconds: 8,
                  trayFloatingLocation: BarTrayFloatingLocation.dynamic,
                  trayItemSpacingOffset: 0,
                  trayHideAppMenusWhenCrowded: false,
                  traySurfaceAttentionItems: false,
                ),
              )
            : null,
        children: <Widget>[
          KitSettingsToggle(
            label: context.tr('Icons in colour'),
            value: s.trayColour,
            enabled: s.showTray,
            note: s.showTray
                ? null
                : context.tr(
                    'Enable System tray above to change icon appearance.',
                  ),
            onChanged: (v) => save((s) => s.copyWith(trayColour: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Collect tray icons'),
            value: s.collapseItems,
            enabled: s.showTray,
            note: !s.showTray
                ? context.tr('System tray is turned off.')
                : s.trayHidden.isNotEmpty || s.trayAlwaysHidden.isNotEmpty
                ? context.tr(
                    'Items marked Hidden below are collected either way; this adds every other icon.',
                  )
                : null,
            onChanged: (v) => save((s) => s.copyWith(collapseItems: v)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        context.tr('Collapse style'),
                        style: KitSettingsType.rowLabel(context),
                      ),
                    ),
                    if (s.trayFold != BarTrayFold.inline)
                      Pressable(
                        onTap: () => save(
                          (s) => s.copyWith(trayFold: BarTrayFold.inline),
                        ),
                        scale: 0.96,
                        child: Text(
                          context.tr('Reset'),
                          style: KitSettingsType.caption(
                            context,
                            color: KitStyle.of(context).accent(
                              context.shellTheme,
                            ),
                          ).copyWith(fontWeight: FontWeight.w500),
                        ),
                      ),
                  ],
                ),
                if (!s.showTray)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      context.tr('System tray is turned off.'),
                      style: KitSettingsType.caption(context),
                    ),
                  )
                else if (s.trayFold == BarTrayFold.controlCenter &&
                    !s.showControlCenter)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      context.tr(
                        'Control Centre is off in the menu bar, so the icons open in a grid instead.',
                      ),
                      style: KitSettingsType.caption(context),
                    ),
                  ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    for (final mode in BarTrayFold.values)
                      KitSettingsChip(
                        label: trayFoldModeLabel(context, mode),
                        selected: s.trayFold == mode,
                        enabled: s.showTray,
                        onTap: () => save((s) => s.copyWith(trayFold: mode)),
                      ),
                  ],
                ),
              ],
            ),
          ),
          KitSettingsSegmentedRow<BarTrayDragModifier>(
            label: context.tr('Drag modifier'),
            enabled: s.showTray,
            value: s.trayDragModifier,
            onReset: s.trayDragModifier != BarTrayDragModifier.alt
                ? () => save(
                    (s) => s.copyWith(trayDragModifier: BarTrayDragModifier.alt),
                  )
                : null,
            options: <KitSegmentOption<BarTrayDragModifier>>[
              const KitSegmentOption<BarTrayDragModifier>(
                value: BarTrayDragModifier.alt,
                label: 'Alt',
              ),
              const KitSegmentOption<BarTrayDragModifier>(
                value: BarTrayDragModifier.shift,
                label: 'Shift',
              ),
              const KitSegmentOption<BarTrayDragModifier>(
                value: BarTrayDragModifier.superKey,
                label: 'Super',
              ),
              const KitSegmentOption<BarTrayDragModifier>(
                value: BarTrayDragModifier.ctrl,
                label: 'Ctrl',
              ),
              KitSegmentOption<BarTrayDragModifier>(
                value: BarTrayDragModifier.none,
                label: context.tr('Off'),
              ),
            ],
            onChanged: (v) => save((s) => s.copyWith(trayDragModifier: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Reveal all sections while dragging'),
            enabled: s.showTray,
            value: s.trayShowAllOnDrag,
            onChanged: (v) => save((s) => s.copyWith(trayShowAllOnDrag: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Enable Always Hidden section'),
            enabled: s.showTray,
            value: s.trayEnableAlwaysHidden,
            onChanged: (v) =>
                save((s) => s.copyWith(trayEnableAlwaysHidden: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Modifier-click for Always Hidden'),
            enabled: s.showTray && s.trayEnableAlwaysHidden,
            value: s.trayModClickAlwaysHidden,
            onChanged: (v) =>
                save((s) => s.copyWith(trayModClickAlwaysHidden: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Double-click for Always Hidden'),
            enabled: s.showTray && s.trayEnableAlwaysHidden,
            value: s.trayDoubleClickAlwaysHidden,
            onChanged: (v) =>
                save((s) => s.copyWith(trayDoubleClickAlwaysHidden: v)),
          ),
          KitSettingsSegmentedRow<BarTrayDividerStyle>(
            label: context.tr('Divider style'),
            enabled: s.showTray,
            value: s.trayDividerStyle,
            onReset: s.trayDividerStyle != BarTrayDividerStyle.chevron
                ? () => save(
                    (s) => s.copyWith(
                      trayDividerStyle: BarTrayDividerStyle.chevron,
                    ),
                  )
                : null,
            options: <KitSegmentOption<BarTrayDividerStyle>>[
              KitSegmentOption<BarTrayDividerStyle>(
                value: BarTrayDividerStyle.chevron,
                label: context.tr('Chevron'),
              ),
              KitSegmentOption<BarTrayDividerStyle>(
                value: BarTrayDividerStyle.dot,
                label: context.tr('Dot'),
              ),
              KitSegmentOption<BarTrayDividerStyle>(
                value: BarTrayDividerStyle.none,
                label: context.tr('None'),
              ),
            ],
            onChanged: (v) => save((s) => s.copyWith(trayDividerStyle: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Show divider'),
            value: s.trayShowDivider,
            enabled: s.showTray,
            onChanged: (v) => save((s) => s.copyWith(trayShowDivider: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Highlight hidden zone'),
            value: s.trayHighlightHidden,
            enabled: s.showTray,
            onChanged: (v) => save((s) => s.copyWith(trayHighlightHidden: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Expand inline on hover'),
            value: s.trayInlineHoverExpand,
            enabled: s.showTray && s.trayFold == BarTrayFold.inline,
            onChanged: (v) =>
                save((s) => s.copyWith(trayInlineHoverExpand: v)),
          ),
          KitSettingsSlider(
            label: context.tr('Hover expand delay'),
            enabled:
                s.showTray &&
                (s.trayFold == BarTrayFold.hover || s.trayInlineHoverExpand),
            value: s.trayHoverDelayMs.toDouble().clamp(0, 1000),
            min: 0,
            max: 1000,
            step: 50,
            text: (v) => context.tr('{} ms', v.round()),
            onReset: s.trayHoverDelayMs != 150
                ? () => save((s) => s.copyWith(trayHoverDelayMs: 150))
                : null,
            onChanged: (v) =>
                save((s) => s.copyWith(trayHoverDelayMs: v.round())),
          ),
          KitSettingsToggle(
            label: context.tr('Expand on scroll'),
            value: s.trayExpandOnScroll,
            enabled: s.showTray,
            onChanged: (v) => save((s) => s.copyWith(trayExpandOnScroll: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Re-hide on outside click'),
            value: s.trayAutoRehideOnOutsideClick,
            enabled: s.showTray,
            onChanged: (v) =>
                save((s) => s.copyWith(trayAutoRehideOnOutsideClick: v)),
          ),
          KitSettingsSegmentedRow<BarTrayRehideStrategy>(
            label: context.tr('Auto-rehide strategy'),
            enabled: s.showTray,
            value: s.trayRehideStrategy,
            onReset: s.trayRehideStrategy != BarTrayRehideStrategy.smart
                ? () => save(
                    (s) => s.copyWith(
                      trayRehideStrategy: BarTrayRehideStrategy.smart,
                    ),
                  )
                : null,
            options: <KitSegmentOption<BarTrayRehideStrategy>>[
              KitSegmentOption<BarTrayRehideStrategy>(
                value: BarTrayRehideStrategy.smart,
                label: context.tr('Smart'),
              ),
              KitSegmentOption<BarTrayRehideStrategy>(
                value: BarTrayRehideStrategy.timed,
                label: context.tr('Timed'),
              ),
              KitSegmentOption<BarTrayRehideStrategy>(
                value: BarTrayRehideStrategy.focusedApp,
                label: context.tr('Focus'),
              ),
            ],
            onChanged: (v) => save((s) => s.copyWith(trayRehideStrategy: v)),
          ),
          KitSettingsSlider(
            label: context.tr('Keep opened hidden items visible'),
            enabled: s.showTray,
            value: s.trayTempShowSeconds.toDouble().clamp(0, 30),
            min: 0,
            max: 30,
            step: 1,
            text: (v) =>
                v.round() == 0 ? context.tr('Off') : context.tr('{} s', v.round()),
            onReset: s.trayTempShowSeconds != 8
                ? () => save((s) => s.copyWith(trayTempShowSeconds: 8))
                : null,
            onChanged: (v) =>
                save((s) => s.copyWith(trayTempShowSeconds: v.round())),
          ),
          KitSettingsSegmentedRow<BarTrayFloatingLocation>(
            label: context.tr('Floating shelf location'),
            enabled: s.showTray && s.trayFold == BarTrayFold.floatingBar,
            value: s.trayFloatingLocation,
            onReset: s.trayFloatingLocation != BarTrayFloatingLocation.dynamic
                ? () => save(
                    (s) => s.copyWith(
                      trayFloatingLocation: BarTrayFloatingLocation.dynamic,
                    ),
                  )
                : null,
            options: <KitSegmentOption<BarTrayFloatingLocation>>[
              KitSegmentOption<BarTrayFloatingLocation>(
                value: BarTrayFloatingLocation.dynamic,
                label: context.tr('Dynamic'),
              ),
              KitSegmentOption<BarTrayFloatingLocation>(
                value: BarTrayFloatingLocation.mousePointer,
                label: context.tr('Pointer'),
              ),
              KitSegmentOption<BarTrayFloatingLocation>(
                value: BarTrayFloatingLocation.triggerIcon,
                label: context.tr('Trigger Icon'),
              ),
            ],
            onChanged: (v) => save((s) => s.copyWith(trayFloatingLocation: v)),
          ),
          KitSettingsSlider(
            label: context.tr('Icon spacing offset'),
            enabled: s.showTray,
            value: s.trayItemSpacingOffset.clamp(-2.0, 8.0),
            min: -2,
            max: 8,
            step: 1,
            text: (v) => '${v.round()} px',
            onReset: s.trayItemSpacingOffset != 0
                ? () => save((s) => s.copyWith(trayItemSpacingOffset: 0))
                : null,
            onChanged: (v) => save((s) => s.copyWith(trayItemSpacingOffset: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Hide app name when expanded'),
            enabled: s.showTray,
            value: s.trayHideAppMenusWhenCrowded,
            onChanged: (v) =>
                save((s) => s.copyWith(trayHideAppMenusWhenCrowded: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Surface attention-seeking icons'),
            enabled: s.showTray,
            value: s.traySurfaceAttentionItems,
            onChanged: (v) =>
                save((s) => s.copyWith(traySurfaceAttentionItems: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Include built-in status items in collapse'),
            note: context.tr(
              'Allow Wi-Fi, Bluetooth, Battery, Volume, and other status pills to tier and collapse alongside tray icons.',
            ),
            value: s.trayCollapseBuiltinStatus,
            onChanged: (v) =>
                save((s) => s.copyWith(trayCollapseBuiltinStatus: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Auto-hide by usage frequency'),
            value: s.trayAutoHideByFreq,
            enabled: s.showTray,
            note: !s.showTray
                ? context.tr('System tray is turned off.')
                : context.tr(
                    'Icons clicked fewer times than the threshold fold automatically.',
                  ),
            onChanged: (v) => save((s) => s.copyWith(trayAutoHideByFreq: v)),
          ),
          KitSettingsRow(
            label: context.tr('Usage threshold'),
            enabled: s.showTray && s.trayAutoHideByFreq,
            note: !s.showTray
                ? context.tr('System tray is turned off.')
                : !s.trayAutoHideByFreq
                ? context.tr('Turn on “Auto-hide by usage frequency” first.')
                : context.tr(
                    'Icons with fewer clicks than this number are folded.',
                  ),
            onReset: s.trayAutoHideThreshold != 3
                ? () => save((s) => s.copyWith(trayAutoHideThreshold: 3))
                : null,
            trailing: KitSettingsStepper(
              value: s.trayAutoHideThreshold,
              min: 1,
              max: 20,
              onChanged: (v) =>
                  save((s) => s.copyWith(trayAutoHideThreshold: v)),
            ),
          ),
          if (trayUsage.counts.isNotEmpty)
            KitSettingsRow(
              label: context.tr('Usage history'),
              note: context.tr('{} recorded', trayUsage.counts.length),
              trailing: KitSettingsButton(
                label: context.tr('Clear history'),
                onTap: trayUsage.clear,
              ),
            ),
          KitSettingsSlider(
            label: context.tr('Fold again after'),
            enabled:
                s.showTray &&
                foldingActive &&
                s.trayFold != BarTrayFold.controlCenter,
            note: !s.showTray
                ? context.tr('System tray is turned off.')
                : !foldingActive
                ? context.tr(
                    'Turn on folding or set an item below to Hidden first.',
                  )
                : s.trayFold == BarTrayFold.controlCenter
                ? context.tr(
                    'Not used while icons sit inside Control Centre.',
                  )
                : null,
            value: s.collapseAutoSeconds.toDouble().clamp(0, 120),
            min: 0,
            max: 120,
            step: 5,
            text: (v) => v.round() == 0
                ? context.tr('Never')
                : context.tr('{} s', v.round()),
            onReset: s.collapseAutoSeconds != 15
                ? () => save((s) => s.copyWith(collapseAutoSeconds: 15))
                : null,
            onChanged: (v) =>
                save((s) => s.copyWith(collapseAutoSeconds: v.round())),
          ),
          KitSettingsRow(
            label: context.tr('Arrange Icons on Menu Bar'),
            note: context.tr(
              'Toggle live drag-reorder and divider shifting directly on the menu bar.',
            ),
            enabled: s.showTray,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                KitSettingsButton(
                  label: context.tr('Search Menu Bar Icons'),
                  onTap: s.showTray ? TrayFoldBus.openSearch : null,
                ),
                const SizedBox(width: 8),
                ValueListenableBuilder<bool>(
                  valueListenable: TrayFoldBus.arrangeMode,
                  builder: (context, active, _) => KitSettingsButton(
                    label: active
                        ? context.tr('Done Arranging')
                        : context.tr('Arrange Icons'),
                    primary: active,
                    onTap: s.showTray ? TrayFoldBus.toggleArrangeMode : null,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      _buildTrayTierOrderSection(
        context,
        s: s,
        save: save,
        services: services,
        trayIds: trayIds,
      ),
      KitSettingsSection(
        title: context.tr('Indicators & Menus'),
        children: <Widget>[
          KitSettingsToggle(
            label: context.tr('Scroll status icons for volume & brightness'),
            note: context.tr(
              'Adjust volume or screen brightness by scrolling over the speaker or brightness icon.',
            ),
            value: s.barStatusScrollActions,
            onReset: !s.barStatusScrollActions
                ? () => save((s) => s.copyWith(barStatusScrollActions: true))
                : null,
            onChanged: (v) =>
                save((s) => s.copyWith(barStatusScrollActions: v)),
          ),
          KitSettingsPair(
            first: KitSettingsSlider(
              label: context.tr('Volume scroll step'),
              value: s.statusScrollVolumeStep,
              min: BarMetric.statusScrollStepMin,
              max: BarMetric.statusScrollStepMax,
              step: 0.01,
              text: (v) => '${(v * 100).round()}%',
              onReset:
                  (s.statusScrollVolumeStep - BarMetric.statusScrollStep)
                          .abs() >
                      0.005
                  ? () => save(
                      (s) => s.copyWith(
                        statusScrollVolumeStep: BarMetric.statusScrollStep,
                      ),
                    )
                  : null,
              onChanged: (v) =>
                  save((s) => s.copyWith(statusScrollVolumeStep: v)),
            ),
            second: KitSettingsSlider(
              label: context.tr('Brightness scroll step'),
              value: s.statusScrollBrightnessStep,
              min: BarMetric.statusScrollStepMin,
              max: BarMetric.statusScrollStepMax,
              step: 0.01,
              text: (v) => '${(v * 100).round()}%',
              onReset:
                  (s.statusScrollBrightnessStep - BarMetric.statusScrollStep)
                          .abs() >
                      0.005
                  ? () => save(
                      (s) => s.copyWith(
                        statusScrollBrightnessStep: BarMetric.statusScrollStep,
                      ),
                    )
                  : null,
              onChanged: (v) =>
                  save((s) => s.copyWith(statusScrollBrightnessStep: v)),
            ),
          ),
          KitSettingsToggle(
            label: context.tr('Always show keyboard layout'),
            note: s.showKeyboard
                ? context.tr(
                    'Keep the layout badge visible even when only one layout is active.',
                  )
                : context.tr('Enable Keyboard layout in the list above first.'),
            value: s.keyboardAlwaysShow,
            enabled: s.showKeyboard,
            onReset: s.keyboardAlwaysShow
                ? () => save((s) => s.copyWith(keyboardAlwaysShow: false))
                : null,
            onChanged: (v) => save((s) => s.copyWith(keyboardAlwaysShow: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Show unread count badge'),
            note: s.showNotifications
                ? null
                : context.tr('Enable Notifications in the list above first.'),
            value: s.bellShowUnreadCount,
            enabled: s.showNotifications,
            onReset: !s.bellShowUnreadCount
                ? () => save((s) => s.copyWith(bellShowUnreadCount: true))
                : null,
            onChanged: (v) => save((s) => s.copyWith(bellShowUnreadCount: v)),
          ),
          KitSettingsSlider(
            label: context.tr('Clipboard history limit'),
            value: s.clipboardLimit.toDouble(),
            min: BarMetric.clipboardLimitMin.toDouble(),
            max: BarMetric.clipboardLimitMax.toDouble(),
            step: 5,
            text: (v) => '${v.round()}',
            onReset: s.clipboardLimit != BarMetric.clipboardLimit
                ? () => save(
                    (s) => s.copyWith(clipboardLimit: BarMetric.clipboardLimit),
                  )
                : null,
            onChanged: (v) =>
                save((s) => s.copyWith(clipboardLimit: v.round())),
          ),
          KitSettingsToggle(
            label: context.tr('Show percentage'),
            note: s.showBattery
                ? null
                : context.tr('Enable Battery in the list above first.'),
            value: s.showBatteryPercent,
            enabled: s.showBattery,
            onReset: s.showBatteryPercent
                ? () => save((s) => s.copyWith(showBatteryPercent: false))
                : null,
            onChanged: (v) => save((s) => s.copyWith(showBatteryPercent: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Show signal & band in Wi-Fi menu'),
            note: context.tr(
              'Clean single-line rows match macOS 26/27; enable for signal strength and frequency details.',
            ),
            value: s.popoverNetworkDetails,
            onReset: s.popoverNetworkDetails
                ? () => save((s) => s.copyWith(popoverNetworkDetails: false))
                : null,
            onChanged: (v) =>
                save((s) => s.copyWith(popoverNetworkDetails: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Show a stop button while recording the screen'),
            value: s.showRecording,
            onChanged: (v) => save((s) => s.copyWith(showRecording: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Show a dot while the microphone is in use'),
            value: s.showMic,
            onChanged: (v) => save((s) => s.copyWith(showMic: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Show places and servers in Recent Items'),
            value: s.recentPlaces,
            onChanged: (v) => save((s) => s.copyWith(recentPlaces: v)),
          ),
          KitSettingsToggle(
            label: context.tr('Show names when the pointer rests on an item'),
            value: s.barTooltipEnabled,
            onReset: !s.barTooltipEnabled
                ? () => save((s) => s.copyWith(barTooltipEnabled: true))
                : null,
            onChanged: (v) => save((s) => s.copyWith(barTooltipEnabled: v)),
          ),
          KitSettingsSlider(
            label: context.tr('Tooltip hover delay'),
            value: s.barTooltipDelayMs.toDouble(),
            min: BarMetric.barTooltipDelayMsMin.toDouble(),
            max: BarMetric.barTooltipDelayMsMax.toDouble(),
            step: 50,
            enabled: s.barTooltipEnabled,
            text: (v) => v.round() == 0
                ? context.tr('None')
                : context.tr('{} ms', v.round()),
            onReset: s.barTooltipDelayMs != BarMetric.barTooltipDelayMs
                ? () => save(
                    (s) => s.copyWith(
                      barTooltipDelayMs: BarMetric.barTooltipDelayMs,
                    ),
                  )
                : null,
            onChanged: (v) =>
                save((s) => s.copyWith(barTooltipDelayMs: v.round())),
          ),
        ],
      ),
      KitSettingsSection(
        title: context.tr('Bar Gestures'),
        children: <Widget>[
          for (final (title, current, onPick)
              in <(
                String,
                BarEmptyClickAction,
                ValueChanged<BarEmptyClickAction>,
              )>[
                (
                  'Double-click empty bar',
                  s.barEmptyDoubleClickAction,
                  (v) => save((s) => s.copyWith(barEmptyDoubleClickAction: v)),
                ),
                (
                  'Middle-click empty bar',
                  s.barEmptyMiddleClickAction,
                  (v) => save((s) => s.copyWith(barEmptyMiddleClickAction: v)),
                ),
              ])
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          context.tr(title),
                          style: KitSettingsType.rowLabel(context),
                        ),
                      ),
                      if (current != BarEmptyClickAction.none)
                        Pressable(
                          onTap: () => onPick(BarEmptyClickAction.none),
                          scale: 0.96,
                          child: Text(
                            context.tr('Reset'),
                            style: KitSettingsType.caption(
                              context,
                              color: KitStyle.of(context).accent(
                                context.shellTheme,
                              ),
                            ).copyWith(fontWeight: FontWeight.w500),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: <Widget>[
                      for (final (action, label)
                          in const <(BarEmptyClickAction, String)>[
                            (BarEmptyClickAction.none, 'None'),
                            (BarEmptyClickAction.overview, 'Overview'),
                            (BarEmptyClickAction.controlCentre, 'Control Center'),
                            (BarEmptyClickAction.notifications, 'Notifications'),
                            (BarEmptyClickAction.toggleAutoHide, 'Auto-Hide'),
                            (BarEmptyClickAction.toggleDnd, 'Do Not Disturb'),
                            (BarEmptyClickAction.toggleCaffeine, 'Caffeine'),
                            (
                              BarEmptyClickAction.toggleTrayFold,
                              'Expand / Collapse Tray',
                            ),
                            (
                              BarEmptyClickAction.toggleTrayAlwaysHidden,
                              'Reveal Always Hidden',
                            ),
                            (
                              BarEmptyClickAction.searchTrayItems,
                              'Search Menu Bar Icons',
                            ),
                            (BarEmptyClickAction.lockScreen, 'Lock Screen'),
                          ])
                        KitSettingsChip(
                          label: context.tr(label),
                          selected: current == action,
                          onTap: () => onPick(action),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          KitSettingsSegmentedRow<BarEmptyScrollAction>(
            label: context.tr('Scroll empty bar'),
            value: s.barEmptyScrollAction,
            onReset: s.barEmptyScrollAction != BarEmptyScrollAction.none
                ? () => save(
                    (s) => s.copyWith(
                      barEmptyScrollAction: BarEmptyScrollAction.none,
                    ),
                  )
                : null,
            options: <KitSegmentOption<BarEmptyScrollAction>>[
              KitSegmentOption<BarEmptyScrollAction>(
                value: BarEmptyScrollAction.none,
                label: context.tr('None'),
              ),
              KitSegmentOption<BarEmptyScrollAction>(
                value: BarEmptyScrollAction.switchWorkspace,
                label: context.tr('Workspaces'),
              ),
              KitSegmentOption<BarEmptyScrollAction>(
                value: BarEmptyScrollAction.volume,
                label: context.tr('Volume'),
              ),
              KitSegmentOption<BarEmptyScrollAction>(
                value: BarEmptyScrollAction.brightness,
                label: context.tr('Brightness'),
              ),
            ],
            onChanged: (v) => save((s) => s.copyWith(barEmptyScrollAction: v)),
          ),
        ],
      ),
    ];
  }
}

/// Visual thumbnail tile representing one [KitStyle] look.
class _LookCard extends StatelessWidget {
  const _LookCard({
    required this.look,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final KitStyle look;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  static const double width = 108;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final own = look.themed(theme);
    final ink = own.colors.textPrimary;
    final accent = look.accent(own);
    final corner = look.corner(9).clamp(0.0, 14.0);
    return Pressable(
      onTap: onTap,
      scale: 0.97,
      child: SizedBox(
        width: width,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            AnimatedContainer(
              duration: KitMotion.duration(context, KitMotion.fade),
              height: 52,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(style.corner(11)),
                border: Border.all(
                  width: 2,
                  color: selected
                      ? style.accent(theme)
                      : theme.colors.textPrimary.withValues(alpha: 0),
                ),
              ),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9),
                decoration: BoxDecoration(
                  color: own.colors.panelBackground.withValues(
                    alpha: look.opaque ? 1 : 0.78,
                  ),
                  borderRadius: BorderRadius.circular(corner),
                  border: Border.all(
                    width: look.borderWidth.clamp(0.5, 2.0),
                    color: look.border(own),
                  ),
                ),
                child: Row(
                  children: <Widget>[
                    Text(
                      'Aa',
                      style: TextStyle(
                        fontFamily: look.fontFamily,
                        package: look.fontPackage,
                        fontSize: 15,
                        fontWeight: look.weight(FontWeight.w600),
                        color: ink,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      width: 24,
                      height: 12,
                      decoration: BoxDecoration(
                        color: accent,
                        borderRadius: BorderRadius.circular(look.pill(12)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 5),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: KitSettingsType.caption(
                context,
                color: selected
                    ? theme.colors.textPrimary
                    : theme.colors.textSecondary,
              ).copyWith(
                fontSize: 11.5,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

typedef _OrderRow = ({
  IconData icon,
  String label,
  bool value,
  ValueChanged<bool> onChanged,
});

/// Drag-reorderable list of status items using canonical [KitSwitch].
class _OrderList extends StatefulWidget {
  const _OrderList({
    required this.ids,
    required this.onReorder,
    required this.rowBuilder,
  });

  final List<String> ids;
  final ValueChanged<List<String>> onReorder;
  final _OrderRow Function(String id) rowBuilder;

  @override
  State<_OrderList> createState() => _OrderListState();
}

class _OrderListState extends State<_OrderList> {
  static const double _h = 44;
  List<String>? _order;
  String? _dragId;
  double _dragTop = 0;

  void _move(double dy) {
    final order = _order!;
    _dragTop = (_dragTop + dy).clamp(0.0, (order.length - 1) * _h);
    final from = order.indexOf(_dragId!);
    final to = ((_dragTop + _h / 2) / _h).floor().clamp(0, order.length - 1);
    if (to != from) {
      order
        ..removeAt(from)
        ..insert(to, _dragId!);
    }
    setState(() {});
  }

  void _end() {
    final order = _order;
    setState(() {
      _order = null;
      _dragId = null;
    });
    if (order != null) widget.onReorder(order);
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    final order = _order ?? widget.ids;

    Widget row(String id) {
      final data = widget.rowBuilder(id);
      final dragging = id == _dragId;
      return AnimatedPositioned(
        key: ValueKey<String>(id),
        duration: dragging
            ? Duration.zero
            : KitMotion.duration(context, KitMotion.enterLarge),
        curve: KitMotion.outCubic,
        left: 0,
        right: 0,
        top: dragging ? _dragTop : order.indexOf(id) * _h,
        height: _h,
        child: AnimatedContainer(
          duration: KitMotion.duration(context, KitMotion.ease),
          decoration: BoxDecoration(
            color: dragging
                ? Color.alphaBlend(
                    ink.withValues(alpha: 0.12),
                    theme.colors.surfaceContainer,
                  )
                : ink.withValues(alpha: 0),
            borderRadius: BorderRadius.circular(style.corner(9)),
            boxShadow: dragging
                ? style.cast(const <BoxShadow>[
                    BoxShadow(color: Color(0x44000000), blurRadius: 12),
                  ])
                : null,
          ),
          padding: const EdgeInsets.only(left: 14, right: 6),
          child: Row(
            children: <Widget>[
              SizedBox(
                width: 20,
                child: BarGlyph(data.icon, size: 14, color: ink),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  data.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: KitSettingsType.rowLabel(context),
                ),
              ),
              Transform.scale(
                scale: 0.88,
                alignment: Alignment.centerRight,
                child: KitSwitch(value: data.value, onChanged: data.onChanged),
              ),
              MouseRegion(
                cursor: SystemMouseCursors.grab,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onVerticalDragStart: (_) => setState(() {
                    _order = List<String>.of(widget.ids);
                    _dragId = id;
                    _dragTop = widget.ids.indexOf(id) * _h;
                  }),
                  onVerticalDragUpdate: (d) => _move(d.delta.dy),
                  onVerticalDragEnd: (_) => _end(),
                  onVerticalDragCancel: _end,
                  child: SizedBox(
                    width: 36,
                    height: _h,
                    child: Center(
                      child: Icon(
                        Icons.drag_handle_rounded,
                        size: 16,
                        color: theme.colors.textTertiary,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return SizedBox(
      height: order.length * _h,
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          for (final id in order)
            if (id != _dragId) row(id),
          if (_dragId != null) row(_dragId!),
        ],
      ),
    );
  }
}

class _InlineTextSettingRow extends StatefulWidget {
  const _InlineTextSettingRow({
    required this.label,
    required this.value,
    required this.hint,
    required this.onChanged,
    this.note,
    this.enabled = true,
    this.maxLength = 40,
  });

  final String label;
  final String value;
  final String hint;
  final String? note;
  final bool enabled;
  final int maxLength;
  final ValueChanged<String> onChanged;

  @override
  State<_InlineTextSettingRow> createState() => _InlineTextSettingRowState();
}

class _InlineTextSettingRowState extends State<_InlineTextSettingRow> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.value,
  );
  bool _suppress = false;
  late String _lastEmitted = widget.value;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onTextChanged);
  }

  @override
  void didUpdateWidget(covariant _InlineTextSettingRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value &&
        widget.value != _lastEmitted &&
        widget.value != _controller.text) {
      _suppress = true;
      _controller.value = TextEditingValue(
        text: widget.value,
        selection: TextSelection.collapsed(offset: widget.value.length),
      );
      _lastEmitted = widget.value;
      _suppress = false;
    }
  }

  @override
  void dispose() {
    _controller
      ..removeListener(_onTextChanged)
      ..dispose();
    super.dispose();
  }

  void _onTextChanged() {
    if (_suppress) return;
    final next = _controller.text;
    _lastEmitted = next;
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    return KitSettingsRow(
      label: widget.label,
      note: widget.note,
      enabled: widget.enabled,
      onReset: widget.enabled && widget.value.isNotEmpty
          ? () {
              _suppress = true;
              _controller.clear();
              _lastEmitted = '';
              _suppress = false;
              widget.onChanged('');
            }
          : null,
      trailing: SizedBox(
        width: 190,
        child: KitSettingsTextField(
          controller: _controller,
          hint: widget.hint,
          autofocus: false,
          maxLength: widget.maxLength,
          onSubmitted: () => widget.onChanged(_controller.text),
        ),
      ),
    );
  }
}

class _CustomTilesSection extends StatefulWidget {
  const _CustomTilesSection({required this.settings, required this.save});

  final BarSettings settings;
  final _Save save;

  @override
  State<_CustomTilesSection> createState() => _CustomTilesSectionState();
}

class _CustomTilesSectionState extends State<_CustomTilesSection> {
  static const List<(String, String, IconData)> _iconChoices =
      <(String, String, IconData)>[
        ('terminal', 'Terminal', Icons.terminal_rounded),
        ('bolt', 'Bolt', BarIcons.boltFill),
        ('play.fill', 'Media', BarIcons.playFill),
        ('folder', 'Folder', BarIcons.folder),
        ('globe', 'Network', BarIcons.globe),
        ('gearshape', 'Settings', BarIcons.gear),
        ('camera', 'Camera', BarIcons.camera),
        ('cup.and.saucer', 'Caffeine', Icons.coffee_rounded),
      ];

  static const List<int?> _accentChoices = <int?>[
    null,
    0x0a84ff,
    0x30d158,
    0xff9f0a,
    0xff453a,
    0xbf5af2,
    0x64d2ff,
  ];

  bool _editingForm = false;
  String? _editingId;
  KitCustomTileKind _kind = KitCustomTileKind.command;
  String _iconName = 'terminal';
  bool _isToggle = false;
  KitTileSize _defaultSize = KitTileSize.s2x1;
  int? _accentRgb;

  final TextEditingController _titleCtrl = TextEditingController();
  final TextEditingController _subtitleCtrl = TextEditingController();
  final TextEditingController _commandCtrl = TextEditingController();
  final TextEditingController _offCommandCtrl = TextEditingController();
  final TextEditingController _statusCommandCtrl = TextEditingController();

  @override
  void dispose() {
    _titleCtrl.dispose();
    _subtitleCtrl.dispose();
    _commandCtrl.dispose();
    _offCommandCtrl.dispose();
    _statusCommandCtrl.dispose();
    super.dispose();
  }

  List<KitCustomTileDef> get _defs => <KitCustomTileDef>[
    for (final raw in widget.settings.ccCustomTiles)
      ?KitCustomTileDef.fromJson(raw),
  ];

  void _openCreate() {
    setState(() {
      _editingForm = true;
      _editingId = null;
      _kind = KitCustomTileKind.command;
      _iconName = 'terminal';
      _isToggle = false;
      _defaultSize = KitTileSize.s2x1;
      _accentRgb = null;
      _titleCtrl.clear();
      _subtitleCtrl.clear();
      _commandCtrl.clear();
      _offCommandCtrl.clear();
      _statusCommandCtrl.clear();
    });
  }

  void _openEdit(KitCustomTileDef def) {
    setState(() {
      _editingForm = true;
      _editingId = def.id;
      _kind = def.kind;
      _iconName = def.iconName ?? 'terminal';
      _isToggle = def.isToggle;
      _defaultSize = def.defaultSize;
      _accentRgb = def.accentRgb;
      _titleCtrl.text = def.title;
      _subtitleCtrl.text = def.subtitle;
      _commandCtrl.text = def.command;
      _offCommandCtrl.text = def.offCommand;
      _statusCommandCtrl.text = def.statusCommand;
    });
  }

  void _saveTile() {
    final title = _titleCtrl.text.trim();
    final command = _commandCtrl.text.trim();
    if (title.isEmpty || command.isEmpty) return;

    final existing = _defs;
    final id = _editingId ?? kitTileRegistry.freshCustomId(title);
    final def = KitCustomTileDef(
      id: id,
      title: title,
      kind: _kind,
      subtitle: _subtitleCtrl.text.trim(),
      iconName: _iconName,
      command: command,
      offCommand: _kind == KitCustomTileKind.command && _isToggle
          ? _offCommandCtrl.text.trim()
          : '',
      statusCommand: _kind == KitCustomTileKind.command && _isToggle
          ? _statusCommandCtrl.text.trim()
          : '',
      isToggle: _kind == KitCustomTileKind.command && _isToggle,
      accentRgb: _accentRgb,
      defaultSize: _defaultSize,
    );
    kitTileRegistry.registerCustom(def);

    final updatedDefs = <KitCustomTileDef>[
      for (final item in existing)
        if (item.id == id) def else item,
      if (!existing.any((item) => item.id == id)) def,
    ];
    widget.save((s) {
      final controls = s.controls.contains(id)
          ? s.controls
          : <String>[...s.controls, id];
      return s.copyWith(
        ccCustomTiles: <Map<String, Object?>>[
          for (final item in updatedDefs) item.toJson(),
        ],
        controls: controls,
      );
    });
    setState(() {
      _editingForm = false;
      _editingId = null;
    });
  }

  void _deleteTile(String id) {
    kitTileRegistry.removeCustom(id);
    final remaining = _defs.where((d) => d.id != id).toList();
    widget.save(
      (s) => s.copyWith(
        ccCustomTiles: <Map<String, Object?>>[
          for (final item in remaining) item.toJson(),
        ],
        controls: s.controls.where((c) => c != id).toList(),
      ),
    );
    if (_editingId == id) {
      setState(() {
        _editingForm = false;
        _editingId = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final defs = _defs;
    return KitSettingsSection(
      title: context.tr('Control Center Custom Tiles'),
      note: context.tr(
        'Create custom shell-command toggles or app shortcut tiles shown in Control Centre.',
      ),
      trailing: KitSettingsButton(
        label: _editingForm
            ? context.tr('Cancel')
            : context.tr('+ Add Custom Tile'),
        onTap: () => _editingForm
            ? setState(() {
                _editingForm = false;
                _editingId = null;
              })
            : _openCreate(),
      ),
      children: <Widget>[
        if (defs.isEmpty && !_editingForm)
          KitSettingsRow(
            label: context.tr('No custom tiles yet'),
            note: context.tr(
              'Tap “+ Add Custom Tile” to run a command or launch a shortcut from Control Centre.',
            ),
            trailing: const SizedBox.shrink(),
          ),
        for (final def in defs)
          KitSettingsRow(
            leading: Icon(
              _iconForTileName(def.iconName),
              size: 16,
              color: def.accentRgb != null
                  ? Color(0xff000000 | def.accentRgb!)
                  : theme.colors.textSecondary,
            ),
            label: def.title,
            note: def.subtitle.isNotEmpty ? def.subtitle : def.command,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                KitSettingsButton(
                  label: context.tr('Edit'),
                  onTap: () => _openEdit(def),
                ),
                const SizedBox(width: 6),
                KitSettingsButton(
                  label: context.tr('Remove'),
                  danger: true,
                  onTap: () => _deleteTile(def.id),
                ),
              ],
            ),
          ),
        if (_editingForm)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        context.tr('Tile type'),
                        style: KitSettingsType.rowLabel(context),
                      ),
                    ),
                    KitSegmentedControl<KitCustomTileKind>(
                      value: _kind,
                      options: <KitSegmentOption<KitCustomTileKind>>[
                        KitSegmentOption<KitCustomTileKind>(
                          value: KitCustomTileKind.command,
                          label: context.tr('Command'),
                        ),
                        KitSegmentOption<KitCustomTileKind>(
                          value: KitCustomTileKind.shortcut,
                          label: context.tr('Shortcut'),
                        ),
                      ],
                      onChanged: (v) => setState(() => _kind = v),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                KitSettingsTextField(
                  controller: _titleCtrl,
                  hint: context.tr('Tile title'),
                  autofocus: false,
                  maxLength: 32,
                  onSubmitted: _saveTile,
                ),
                const SizedBox(height: 8),
                KitSettingsTextField(
                  controller: _subtitleCtrl,
                  hint: context.tr('Subtitle (optional)'),
                  autofocus: false,
                  maxLength: 48,
                  onSubmitted: _saveTile,
                ),
                const SizedBox(height: 8),
                KitSettingsTextField(
                  controller: _commandCtrl,
                  hint: _kind == KitCustomTileKind.command
                      ? context.tr('Shell command (e.g. warp-cli connect)')
                      : context.tr('Command to launch'),
                  autofocus: false,
                  maxLength: 160,
                  onSubmitted: _saveTile,
                ),
                if (_kind == KitCustomTileKind.command) ...<Widget>[
                  const SizedBox(height: 10),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          context.tr('Toggleable state'),
                          style: KitSettingsType.rowLabel(context),
                        ),
                      ),
                      KitSwitch(
                        value: _isToggle,
                        onChanged: (v) => setState(() => _isToggle = v),
                      ),
                    ],
                  ),
                  if (_isToggle) ...<Widget>[
                    const SizedBox(height: 8),
                    KitSettingsTextField(
                      controller: _offCommandCtrl,
                      hint: context.tr('Off command (optional)'),
                      autofocus: false,
                      maxLength: 160,
                      onSubmitted: _saveTile,
                    ),
                    const SizedBox(height: 8),
                    KitSettingsTextField(
                      controller: _statusCommandCtrl,
                      hint: context.tr('Status check command (exit 0 = active)'),
                      autofocus: false,
                      maxLength: 160,
                      onSubmitted: _saveTile,
                    ),
                  ],
                ],
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        context.tr('Default size'),
                        style: KitSettingsType.rowLabel(context),
                      ),
                    ),
                    KitSegmentedControl<KitTileSize>(
                      value: _defaultSize,
                      options: const <KitSegmentOption<KitTileSize>>[
                        KitSegmentOption<KitTileSize>(
                          value: KitTileSize.s1x1,
                          label: '1×1',
                        ),
                        KitSegmentOption<KitTileSize>(
                          value: KitTileSize.s2x1,
                          label: '2×1',
                        ),
                      ],
                      onChanged: (v) => setState(() => _defaultSize = v),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    for (final (name, label, icon) in _iconChoices)
                      KitSettingsChip(
                        label: context.tr(label),
                        icon: icon,
                        selected: _iconName == name,
                        onTap: () => setState(() => _iconName = name),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    Text(
                      context.tr('Accent colour'),
                      style: KitSettingsType.caption(context),
                    ),
                    for (final rgb in _accentChoices)
                      KitSettingsSwatch(
                        color: rgb == null
                            ? KitStyle.of(context).accent(theme)
                            : Color(0xff000000 | rgb),
                        selected: _accentRgb == rgb,
                        onTap: () => setState(() => _accentRgb = rgb),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: <Widget>[
                    KitSettingsButton(
                      label: context.tr('Cancel'),
                      onTap: () => setState(() {
                        _editingForm = false;
                        _editingId = null;
                      }),
                    ),
                    const SizedBox(width: 8),
                    KitSettingsButton(
                      label: context.tr('Save'),
                      primary: true,
                      onTap: _saveTile,
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }

  static IconData _iconForTileName(String? name) => switch (name) {
    'bolt' => BarIcons.boltFill,
    'play.fill' => BarIcons.playFill,
    'folder' => BarIcons.folder,
    'globe' => BarIcons.globe,
    'gearshape' => BarIcons.gear,
    'camera' => BarIcons.camera,
    'cup.and.saucer' => Icons.coffee_rounded,
    _ => Icons.terminal_rounded,
  };
}

class _QuickActionsCustomSection extends StatefulWidget {
  const _QuickActionsCustomSection({required this.settings, required this.save});

  final BarSettings settings;
  final _Save save;

  @override
  State<_QuickActionsCustomSection> createState() =>
      _QuickActionsCustomSectionState();
}

class _QuickActionsCustomSectionState
    extends State<_QuickActionsCustomSection> {
  static const List<(String, String, IconData)> _iconChoices =
      <(String, String, IconData)>[
        ('terminal', 'Terminal', Icons.terminal_rounded),
        ('bolt', 'Bolt', BarIcons.boltFill),
        ('folder', 'Folder', BarIcons.folder),
        ('globe', 'Network', BarIcons.globe),
        ('gearshape', 'Settings', BarIcons.gear),
        ('camera', 'Camera', BarIcons.camera),
        ('play.fill', 'Media', BarIcons.playFill),
      ];

  bool _editing = false;
  String? _editingId;
  String _iconName = 'terminal';
  final TextEditingController _labelCtrl = TextEditingController();
  final TextEditingController _commandCtrl = TextEditingController();

  @override
  void dispose() {
    _labelCtrl.dispose();
    _commandCtrl.dispose();
    super.dispose();
  }

  void _openCreate() {
    setState(() {
      _editing = true;
      _editingId = null;
      _iconName = 'terminal';
      _labelCtrl.clear();
      _commandCtrl.clear();
    });
  }

  void _openEdit(Map<String, Object?> item) {
    setState(() {
      _editing = true;
      _editingId = item['id'] as String?;
      _iconName = (item['iconName'] as String?) ?? 'terminal';
      _labelCtrl.text = (item['label'] as String?) ?? '';
      _commandCtrl.text = (item['command'] as String?) ?? '';
    });
  }

  String _freshActionId(String label) {
    final slug = label
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final base = slug.isEmpty ? 'action' : slug;
    final taken = <String>{
      for (final entry in widget.settings.quickActionsCustom)
        if (entry['id'] is String) entry['id'] as String,
    };
    var candidate = 'qa_$base';
    var n = 2;
    while (taken.contains(candidate)) {
      candidate = 'qa_${base}_$n';
      n++;
    }
    return candidate;
  }

  void _saveAction() {
    final label = _labelCtrl.text.trim();
    final command = _commandCtrl.text.trim();
    if (label.isEmpty || command.isEmpty) return;
    final id = _editingId ?? _freshActionId(label);
    widget.save(
      (s) => s.withQuickActionCustom(<String, Object?>{
        'id': id,
        'label': label,
        'iconName': _iconName,
        'command': command,
      }),
    );
    setState(() {
      _editing = false;
      _editingId = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final actions = widget.settings.quickActionsCustom;
    final theme = context.shellTheme;
    return KitSettingsSection(
      title: context.tr('Quick Actions Widget Shortcuts'),
      note: context.tr(
        'Custom command buttons displayed inside the Quick Actions Notification Center widget.',
      ),
      trailing: KitSettingsButton(
        label: _editing ? context.tr('Cancel') : context.tr('+ Add Action'),
        onTap: () => _editing
            ? setState(() {
                _editing = false;
                _editingId = null;
              })
            : _openCreate(),
      ),
      children: <Widget>[
        if (actions.isEmpty && !_editing)
          KitSettingsRow(
            label: context.tr('Using default Quick Actions'),
            note: context.tr(
              'Tap “+ Add Action” to define custom command shortcuts.',
            ),
            trailing: const SizedBox.shrink(),
          ),
        for (final item in actions)
          if (item['id'] is String && item['label'] is String)
            KitSettingsRow(
              leading: Icon(
                _CustomTilesSectionState._iconForTileName(
                  item['iconName'] as String?,
                ),
                size: 16,
                color: theme.colors.textSecondary,
              ),
              label: item['label'] as String,
              note: item['command'] as String?,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  KitSettingsButton(
                    label: context.tr('Edit'),
                    onTap: () => _openEdit(item),
                  ),
                  const SizedBox(width: 6),
                  KitSettingsButton(
                    label: context.tr('Remove'),
                    danger: true,
                    onTap: () => widget.save(
                      (s) => s.withoutQuickActionCustom(item['id'] as String),
                    ),
                  ),
                ],
              ),
            ),
        if (_editing)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                KitSettingsTextField(
                  controller: _labelCtrl,
                  hint: context.tr('Action label'),
                  autofocus: false,
                  maxLength: 28,
                  onSubmitted: _saveAction,
                ),
                const SizedBox(height: 8),
                KitSettingsTextField(
                  controller: _commandCtrl,
                  hint: context.tr('Command to launch'),
                  autofocus: false,
                  maxLength: 160,
                  onSubmitted: _saveAction,
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    for (final (name, label, icon) in _iconChoices)
                      KitSettingsChip(
                        label: context.tr(label),
                        icon: icon,
                        selected: _iconName == name,
                        onTap: () => setState(() => _iconName = name),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: <Widget>[
                    KitSettingsButton(
                      label: context.tr('Cancel'),
                      onTap: () => setState(() {
                        _editing = false;
                        _editingId = null;
                      }),
                    ),
                    const SizedBox(width: 8),
                    KitSettingsButton(
                      label: context.tr('Save'),
                      primary: true,
                      onTap: _saveAction,
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _AboutImagePickerRow extends StatefulWidget {
  const _AboutImagePickerRow({
    required this.path,
    required this.onChanged,
    this.label,
    this.hint,
  });

  final String path;
  final ValueChanged<String> onChanged;
  final String? label;
  final String? hint;

  @override
  State<_AboutImagePickerRow> createState() => _AboutImagePickerRowState();
}

class _AboutImagePickerRowState extends State<_AboutImagePickerRow> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.path,
  );
  bool _picking = false;

  @override
  void didUpdateWidget(covariant _AboutImagePickerRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.path != oldWidget.path && _controller.text != widget.path) {
      _controller.text = widget.path;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    if (_picking) return;
    setState(() => _picking = true);
    try {
      String chosen = '';
      final zenity = await runDetached('zenity', const <String>[
        '--file-selection',
        '--file-filter=Images | *.png *.jpg *.jpeg *.webp *.gif',
      ]);
      if (zenity.exitCode == 0 && zenity.stdout.trim().isNotEmpty) {
        chosen = zenity.stdout.trim().split('\n').first.trim();
      } else {
        final kdialog = await runDetached('kdialog', const <String>[
          '--getopenfilename',
          '.',
          'Images (*.png *.jpg *.jpeg *.webp *.gif)',
        ]);
        if (kdialog.exitCode == 0 && kdialog.stdout.trim().isNotEmpty) {
          chosen = kdialog.stdout.trim().split('\n').first.trim();
        }
      }
      if (chosen.isNotEmpty && mounted) {
        _controller.text = chosen;
        widget.onChanged(chosen);
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            widget.label ?? context.tr('Custom device artwork'),
            style: KitSettingsType.rowLabel(context),
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              Expanded(
                child: KitSettingsTextField(
                  controller: _controller,
                  autofocus: false,
                  maxLength: 512,
                  hint:
                      widget.hint ??
                      context.tr(
                        'Optional PNG/JPEG/WebP path (leave blank for built-in artwork)',
                      ),
                  onSubmitted: () => widget.onChanged(_controller.text.trim()),
                ),
              ),
              const SizedBox(width: 8),
              KitSettingsButton(
                label: context.tr('Choose Image…'),
                onTap: _picking ? null : _pickFile,
              ),
              if (widget.path.isNotEmpty) ...<Widget>[
                const SizedBox(width: 6),
                KitSettingsButton(
                  label: context.tr('Reset'),
                  onTap: () {
                    _controller.clear();
                    widget.onChanged('');
                  },
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _SystemIconChoiceChip extends StatelessWidget {
  const _SystemIconChoiceChip({
    required this.meta,
    required this.selected,
    required this.colorful,
    required this.onTap,
  });

  final SystemMenuIconMeta meta;
  final bool selected;
  final bool colorful;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final fg = selected ? style.onAccent(theme) : theme.colors.textPrimary;
    final dark = theme.brightness == Brightness.dark;
    final shape = BorderRadius.circular(style.corner(8));
    return Pressable(
      onTap: onTap,
      scale: 0.96,
      wash: true,
      darken: selected,
      shape: shape,
      child: Container(
        height: 28,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: selected
              ? accent
              : theme.colors.textPrimary.withValues(
                  alpha: dark ? 0.08 : 0.05,
                ),
          borderRadius: shape,
          border: Border.all(
            color: selected
                ? accent
                : theme.colors.textPrimary.withValues(alpha: 0.12),
            width: 0.8,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            SystemMenuGlyph(
              iconId: meta.id,
              size: 14,
              ink: fg,
              colorful: colorful,
            ),
            const SizedBox(width: 6),
            Text(
              context.tr(meta.label),
              style: KitSettingsType.button(context, color: fg),
            ),
          ],
        ),
      ),
    );
  }
}

/// Interactive Liquid Glass preview card showing live refraction & frost
/// progression across the continuous `Clear <-> Tinted` slider.
class _LiquidGlassPreviewCard extends StatelessWidget {
  const _LiquidGlassPreviewCard({
    required this.frost,
    required this.useSystemGlass,
  });

  final double frost;
  final bool useSystemGlass;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final dark = theme.brightness == Brightness.dark;
    final material = kitMaterialOf(context, KitTier.popover);
    final ink = dark ? const Color(0xffffffff) : const Color(0xff141820);
    final softInk = ink.withValues(alpha: 0.65);

    Widget pill({required double width, required Widget child}) => SizedBox(
      width: width,
      height: 36,
      child: KitGlass(
        material: material,
        tier: KitTier.popover,
        radius: 18,
        child: Center(child: child),
      ),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: SizedBox(
          height: 112,
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              // Scenic sky + foliage + sunlit architectural backdrop so both
              // clear refraction and frosted legibility are immediately legible.
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: <Color>[
                      Color(0xff5fa8e8),
                      Color(0xff9ad0f5),
                      Color(0xff4f8f54),
                      Color(0xff2d5a34),
                    ],
                    stops: <double>[0.0, 0.42, 0.72, 1.0],
                  ),
                ),
              ),
              Positioned(
                right: -24,
                top: -12,
                child: Container(
                  width: 150,
                  height: 92,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(46),
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: <Color>[Color(0xfff5f3ec), Color(0xffcfd7df)],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 14,
                right: 14,
                top: 14,
                child: Row(
                  children: <Widget>[
                    pill(
                      width: 68,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: <Widget>[
                          Icon(BarIcons.wifi, size: 15, color: ink),
                          Icon(BarIcons.bluetooth, size: 15, color: ink),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    pill(
                      width: 36,
                      child: Icon(BarIcons.sunMax, size: 15, color: ink),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: SizedBox(
                        height: 36,
                        child: KitGlass(
                          material: material,
                          tier: KitTier.popover,
                          radius: 18,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Row(
                              children: <Widget>[
                                Icon(
                                  Icons.search,
                                  size: 14,
                                  color: softInk,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  context.tr('Search'),
                                  style: KitSettingsType.note(
                                    context,
                                  ).copyWith(color: softInk),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Positioned(
                left: 14,
                right: 14,
                bottom: 10,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Text(
                      useSystemGlass
                          ? context.tr('Follow system')
                          : frost <= 0.25
                          ? context.tr('Clear glass')
                          : frost >= 0.75
                          ? context.tr('Tinted')
                          : context.tr('Balanced'),
                      style: KitSettingsType.note(context).copyWith(
                        color: const Color(0xffffffff),
                        shadows: const <Shadow>[
                          Shadow(color: Color(0x66000000), blurRadius: 4),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shared chip-selector row with per-row Reset link for open/popover animations.
Widget _motionChipRow<M>(
  BuildContext context, {
  required String label,
  required M value,
  required M defaultValue,
  required List<M> values,
  required String Function(M) labelFor,
  required ValueChanged<M> onSelected,
}) => Padding(
  padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      Row(
        children: <Widget>[
          Expanded(
            child: Text(label, style: KitSettingsType.rowLabel(context)),
          ),
          if (value != defaultValue)
            Pressable(
              onTap: () => onSelected(defaultValue),
              scale: 0.96,
              child: Text(
                context.tr('Reset'),
                style: KitSettingsType.caption(
                  context,
                  color: KitStyle.of(context).accent(context.shellTheme),
                ).copyWith(fontWeight: FontWeight.w500),
              ),
            ),
        ],
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: <Widget>[
          for (final motion in values)
            KitSettingsChip(
              label: labelFor(motion),
              selected: value == motion,
              onTap: () => onSelected(motion),
            ),
        ],
      ),
    ],
  ),
);
