import 'package:denial_design/kit_controls.dart' show KitSegmentOption;
import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_layer.dart'
    show KitPanelKind, kitSceneRect, showKitPanel;
import 'package:denial_design/kit_panel_place.dart' show KitEdge;
import 'package:denial_design/kit_settings.dart' show showKitSettings;
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../island/island.dart' show islandHomeModuleId, setIslandHomeModuleId;
import '../panels/surface_monitor_override_controls.dart'
    show SurfaceCornerRadiiControls;

/// Default card module list when an Island instance has no explicit subset.
const List<String> defaultIslandCardModules = <String>[
  'media',
  'timer',
  'privacy',
  'notifications',
  'charging',
  'home',
];

/// Localized label for a standalone Dynamic Island placement mode.
String islandPlacementModeLabel(String mode, {required bool chinese}) =>
    switch (mode) {
      'edgeNotch' => chinese ? '屏幕刘海' : 'Edge Notch',
      'topFloating' => chinese ? '顶部悬浮' : 'Top Floating',
      'bottomFloating' => chinese ? '底部悬浮' : 'Bottom Floating',
      'cornerHud' => chinese ? '角落悬窗' : 'Corner HUD',
      'bar' => chinese ? '嵌入顶栏' : 'Embedded in Bar',
      _ => mode,
    };

String _cardModuleLabel(String id, {required bool chinese}) => switch (id) {
  'media' => chinese ? '媒体播放' : 'Media',
  'timer' => chinese ? '计时器' : 'Timer',
  'privacy' => chinese ? '隐私指示' : 'Privacy',
  'notifications' => chinese ? '通知摘要' : 'Notifications',
  'charging' => chinese ? '电池充电' : 'Charging',
  'home' => chinese ? '快捷主页' : 'Home Card',
  _ => id,
};

ShellSurfaceInstanceConfig resolveStandaloneIslandSeed(
  String surfaceId, {
  String fallbackMode = 'edgeNotch',
  double fallbackHeight = 34.0,
}) {
  final existing = shellSurfaceInstances.byId(surfaceId);
  if (existing != null) return existing;
  final manifest = shellManifestRegistry.resolveActive(kitPreset.value);
  final spec = manifest?.surfaceById(surfaceId);
  if (spec != null) {
    return ShellSurfaceInstanceConfig.fromManifestSurface(spec);
  }
  return ShellSurfaceInstanceConfig(
    surfaceId: surfaceId,
    kind: ShellSurfaceInstanceKind.island,
    name: surfaceId == 'island' ? 'Dynamic Island' : surfaceId,
    edge: fallbackMode == 'bottomFloating'
        ? ShellSurfaceEdge.bottom
        : ShellSurfaceEdge.top,
    thickness: fallbackHeight.clamp(24.0, 56.0).toDouble(),
    reserveWorkArea: false,
    islandMode: fallbackMode,
    cardModules: defaultIslandCardModules,
  );
}

/// Inserts or updates the [ShellSurfaceInstanceConfig] for standalone Island
/// [surfaceId], seeding from active manifest specs on first edit.
void upsertStandaloneIslandInstance(
  String surfaceId,
  ShellSurfaceInstanceConfig Function(ShellSurfaceInstanceConfig cur) update, {
  String fallbackMode = 'edgeNotch',
  double fallbackHeight = 34.0,
}) {
  final seed = resolveStandaloneIslandSeed(
    surfaceId,
    fallbackMode: fallbackMode,
    fallbackHeight: fallbackHeight,
  );
  shellSurfaceInstances.upsert(update(seed));
}

/// Opens the anchored live configuration popover for a standalone Dynamic Island
/// (`island.host`) clicked or secondary-clicked during `kitDesktopEditMode`.
void showIslandLiveEditPopover({
  required WidgetRef ref,
  required GlobalKey anchorKey,
  required String surfaceId,
  required int monitorId,
  String fallbackMode = 'edgeNotch',
  double fallbackHeight = 34.0,
}) {
  final anchor = kitSceneRect(anchorKey);
  if (anchor == null) return;
  final seed = resolveStandaloneIslandSeed(
    surfaceId,
    fallbackMode: fallbackMode,
    fallbackHeight: fallbackHeight,
  );
  final mode = seed.islandMode ?? fallbackMode;
  final edge = switch (mode) {
    'bottomFloating' => KitEdge.bottom,
    'cornerHud' => (seed.yNorm ?? 0.03) > 0.5 ? KitEdge.bottom : KitEdge.top,
    _ => KitEdge.top,
  };
  showKitPanel(
    ref: ref,
    panelId: 'island.edit:$surfaceId',
    debugLabel: 'Island Live Edit $surfaceId',
    monitorId: monitorId,
    anchor: anchor,
    edge: edge,
    hostExtent: seed.thickness,
    gap: 10,
    radius: 16.0,
    width: 356,
    kind: KitPanelKind.popover,
    builder: (context, close) => ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 540),
      child: SingleChildScrollView(
        child: _IslandLiveEditPopoverBody(
          ref: ref,
          surfaceId: surfaceId,
          fallbackMode: fallbackMode,
          fallbackHeight: fallbackHeight,
          onClose: close,
        ),
      ),
    ),
  );
}

class _IslandLiveEditPopoverBody extends StatefulWidget {
  const _IslandLiveEditPopoverBody({
    required this.ref,
    required this.surfaceId,
    required this.fallbackMode,
    required this.fallbackHeight,
    required this.onClose,
  });

  final WidgetRef ref;
  final String surfaceId;
  final String fallbackMode;
  final double fallbackHeight;
  final VoidCallback onClose;

  @override
  State<_IslandLiveEditPopoverBody> createState() =>
      _IslandLiveEditPopoverBodyState();
}

class _IslandLiveEditPopoverBodyState
    extends State<_IslandLiveEditPopoverBody> {
  bool _showCorners = false;

  void _onExternal() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    shellSurfaceInstances.addListener(_onExternal);
    kitModules.addListener(_onExternal);
    islandHomeModuleId.addListener(_onExternal);
  }

  @override
  void dispose() {
    shellSurfaceInstances.removeListener(_onExternal);
    kitModules.removeListener(_onExternal);
    islandHomeModuleId.removeListener(_onExternal);
    super.dispose();
  }

  void _mutate(
    ShellSurfaceInstanceConfig Function(ShellSurfaceInstanceConfig cur) update,
  ) {
    upsertStandaloneIslandInstance(
      widget.surfaceId,
      update,
      fallbackMode: widget.fallbackMode,
      fallbackHeight: widget.fallbackHeight,
    );
  }

  void _switchMode(ShellSurfaceInstanceConfig inst, String nextMode) {
    _mutate((cur) {
      double? nextX = cur.xNorm;
      double? nextY = cur.yNorm;
      switch (nextMode) {
        case 'edgeNotch':
          nextX = 0.5;
          nextY = 0.0;
        case 'topFloating':
          nextX = 0.5;
          nextY = 0.02;
        case 'bottomFloating':
          nextX = 0.5;
          nextY = 0.96;
        case 'cornerHud':
          if (cur.islandMode != 'cornerHud') {
            nextX = 0.98;
            nextY = 0.03;
          }
        case 'bar':
          nextX = null;
          nextY = null;
      }
      return cur.copyWith(
        islandMode: () => nextMode,
        edge: nextMode == 'bottomFloating'
            ? ShellSurfaceEdge.bottom
            : ShellSurfaceEdge.top,
        xNorm: () => nextX,
        yNorm: () => nextY,
      );
    });
    if (nextMode == 'bar') {
      widget.onClose();
    }
  }

  void _toggleModule(ShellSurfaceInstanceConfig inst, String moduleId) {
    final active = List<String>.of(inst.cardModules ?? defaultIslandCardModules);
    if (active.contains(moduleId)) {
      active.remove(moduleId);
    } else {
      active.add(moduleId);
    }
    _mutate((cur) => cur.copyWith(cardModules: () => active));
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final accent = KitStyle.of(context).accent(theme);
    final inst = resolveStandaloneIslandSeed(
      widget.surfaceId,
      fallbackMode: widget.fallbackMode,
      fallbackHeight: widget.fallbackHeight,
    );
    final mode = inst.islandMode ?? widget.fallbackMode;
    final selectedModules = inst.cardModules ?? defaultIslandCardModules;
    final customModules = kitModules.all
        .where((m) => !m.id.startsWith('panel.'))
        .toList(growable: false);
    final activeCustomId = islandHomeModuleId.value;

    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(KitIcons.sparkles, size: 16, color: accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  zh ? '灵动岛配置' : 'Dynamic Island',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: KitSettingsType.rowLabel(
                    context,
                  ).copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              KitSettingsButton(
                label: zh ? '完成' : 'Done',
                primary: true,
                onTap: () {
                  widget.onClose();
                  kitDesktopEditMode.value = false;
                },
              ),
            ],
          ),
          const SizedBox(height: 10),
          KitSettingsSection(
            title: zh ? '放置模式与外观' : 'Placement & Appearance',
            bottomGap: 8,
            children: <Widget>[
              KitSettingsSegmentedRow<String>(
                label: zh ? '位置模式' : 'Mode',
                expanded: true,
                value: mode,
                options: <KitSegmentOption<String>>[
                  KitSegmentOption(value: 'edgeNotch', label: zh ? '刘海' : 'Notch'),
                  KitSegmentOption(value: 'topFloating', label: zh ? '顶浮' : 'Top'),
                  KitSegmentOption(
                    value: 'bottomFloating',
                    label: zh ? '底浮' : 'Bottom',
                  ),
                  KitSegmentOption(value: 'cornerHud', label: zh ? '角标' : 'Corner'),
                  KitSegmentOption(value: 'bar', label: zh ? '栏内' : 'Bar'),
                ],
                onChanged: (next) => _switchMode(inst, next),
              ),
              KitSettingsSlider(
                label: zh ? '高度' : 'Height',
                value: inst.thickness.clamp(24.0, 56.0).toDouble(),
                min: 24,
                max: 56,
                step: 1,
                text: (v) => '${v.round()} px',
                onChanged: (v) =>
                    _mutate((cur) => cur.copyWith(thickness: v.roundToDouble())),
              ),
              KitSettingsSlider(
                label: zh ? '静态长度占比' : 'Resting Length',
                value: (inst.lengthPercent ?? 40.0).clamp(20.0, 100.0).toDouble(),
                min: 20,
                max: 100,
                step: 2,
                text: (v) => inst.lengthPercent == null
                    ? (zh ? '自动' : 'Auto')
                    : '${v.round()}%',
                onReset: inst.lengthPercent != null
                    ? () => _mutate((cur) => cur.copyWith(lengthPercent: () => null))
                    : null,
                onChanged: (v) => _mutate(
                  (cur) => cur.copyWith(lengthPercent: () => v.roundToDouble()),
                ),
              ),
              KitSettingsSlider(
                label: zh ? '背景不透明度' : 'Background Opacity',
                value: inst.backgroundOpacity ?? 0.92,
                min: 0.0,
                max: 1.0,
                step: 0.05,
                text: (v) => inst.backgroundOpacity == null
                    ? (zh ? '默认' : 'Default')
                    : '${(v * 100).round()}%',
                onReset: inst.backgroundOpacity != null
                    ? () => _mutate(
                        (cur) => cur.copyWith(backgroundOpacity: () => null),
                      )
                    : null,
                onChanged: (v) => _mutate(
                  (cur) => cur.copyWith(backgroundOpacity: () => v),
                ),
              ),
              KitSettingsActionRow(
                label: zh ? '四角独立圆角' : '4-Corner Radii',
                trailingText: inst.hasCustomCorners
                    ? (zh ? '已定制' : 'Custom')
                    : (zh ? '默认' : 'Default'),
                onTap: () => setState(() => _showCorners = !_showCorners),
              ),
              if (_showCorners) ...<Widget>[
                SurfaceCornerRadiiControls(
                  zh: zh,
                  topLeft: inst.radiusTopLeft,
                  topRight: inst.radiusTopRight,
                  bottomLeft: inst.radiusBottomLeft,
                  bottomRight: inst.radiusBottomRight,
                  onChanged: ({tl, tr, bl, br, bool resetAll = false}) => _mutate(
                    (cur) => cur.copyWith(
                      radiusTopLeft:
                          tl == null && !resetAll ? null : () => tl,
                      radiusTopRight:
                          tr == null && !resetAll ? null : () => tr,
                      radiusBottomLeft:
                          bl == null && !resetAll ? null : () => bl,
                      radiusBottomRight:
                          br == null && !resetAll ? null : () => br,
                    ),
                  ),
                ),
                if (inst.hasCustomCorners)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
                    child: KitSettingsButton(
                      label: zh ? '恢复默认圆角' : 'Reset All 4 Corners',
                      onTap: () => _mutate(
                        (cur) => cur.copyWith(
                          radiusTopLeft: () => null,
                          radiusTopRight: () => null,
                          radiusBottomLeft: () => null,
                          radiusBottomRight: () => null,
                        ),
                      ),
                    ),
                  ),
              ],
            ],
          ),
          KitSettingsSection(
            title: zh ? '展开卡片模块与可视化' : 'Expanded Card Modules',
            bottomGap: 8,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    for (final id in defaultIslandCardModules)
                      KitSettingsChip(
                        label: _cardModuleLabel(id, chinese: zh),
                        selected: selectedModules.contains(id),
                        onTap: () => _toggleModule(inst, id),
                      ),
                  ],
                ),
              ),
              KitSettingsToggle(
                label: zh ? '显示实时歌词' : 'Show Lyrics',
                value: inst.showLyrics ?? true,
                onChanged: (v) =>
                    _mutate((cur) => cur.copyWith(showLyrics: () => v)),
              ),
              KitSettingsToggle(
                label: zh ? '显示音频频谱' : 'Show Audio Spectrum',
                value: inst.showSpectrum ?? true,
                onChanged: (v) =>
                    _mutate((cur) => cur.copyWith(showSpectrum: () => v)),
              ),
            ],
          ),
          if (customModules.isNotEmpty)
            KitSettingsSection(
              title: zh ? '自定义主页模块' : 'Custom Home Module',
              bottomGap: 8,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: <Widget>[
                      KitSettingsChip(
                        label: zh ? '默认主页卡' : 'Built-in Home',
                        selected: activeCustomId == null,
                        onTap: () => setIslandHomeModuleId(null),
                      ),
                      for (final mod in customModules)
                        KitSettingsChip(
                          label: mod.name.isNotEmpty ? mod.name : mod.id,
                          selected: activeCustomId == mod.id,
                          onTap: () => setIslandHomeModuleId(mod.id),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          KitSettingsButton(
            label: zh ? '在 Studio 中打开灵动岛设置…' : 'Open Island Settings in Studio…',
            onTap: () {
              widget.onClose();
              kitDesktopEditMode.value = false;
              showKitSettings(ref: widget.ref, page: 'shell.bar', tab: 'island');
            },
          ),
        ],
      ),
    );
  }
}
