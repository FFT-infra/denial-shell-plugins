import 'dart:async';

import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_settings_diff.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show KitBarMode, shellSurfaceRuntime;
import 'package:denial_module_engine/shell_preset.dart';
import 'package:denial_module_engine/shell_script_runtime.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_preferences.dart';
import '../bar_settings.dart';
import 'custom_preset_builder_sheet.dart';

/// Computes live preset diff summary against [preset] including appearance,
/// bar, and dock settings.
ShellPresetDiffSummary liveShellPresetDiff(
  ShellPreset preset,
  BarSettings settings,
) {
  final hasGlassOv =
      kitSurfaceMode.value != null ||
      kitPanelStyle.value != null ||
      kitWidgetStyle.value != null ||
      (kitGlassFrost.value - KitGlassFrostNotifier.defaultValue).abs() > 0.01 ||
      kitGlassFollowSystem.value ||
      (kitGlassRefraction.value - 1.0).abs() > 0.01 ||
      (kitGlassRim.value - 1.0).abs() > 0.01 ||
      (kitGlassBlur.value - 1.0).abs() > 0.01 ||
      kitGlassSurfaces.hasAnyOverrides;
  return computeShellPresetDiff(
    presetLook: preset.look,
    activeLook: kitStyle.chosen,
    presetBarMode: preset.barMode,
    activeBarMode: shellSurfaceRuntime.barMode.key,
    presetDockVisible: preset.dockVisible,
    activeDockVisible: kitDockEnabled.value,
    presetBar: preset.bar,
    activeBar: settings.layoutJson(),
    presetDock: preset.dock,
    activeDock: shellSurfaceRuntime.dockRuntime().layout,
    hasSurfaceOrGlassOverrides: hasGlassOv,
  );
}

/// Top header card inside `shell.home` ("桌面风格"):
/// - Displays natural human status pill ("当前：macOS（跟随预设）" or "已微调 N 项")
/// - Opens inline Live Diff Inspector with single-group restore
/// - Opens no-code "另存为我的风格" builder with Settings hub layout editor
class ShellHomeStyleStatusCard extends ConsumerStatefulWidget {
  const ShellHomeStyleStatusCard({
    required this.activePreset,
    required this.settings,
    super.key,
  });

  final ShellPreset activePreset;
  final BarSettings settings;

  @override
  ConsumerState<ShellHomeStyleStatusCard> createState() =>
      _ShellHomeStyleStatusCardState();
}

class _ShellHomeStyleStatusCardState
    extends ConsumerState<ShellHomeStyleStatusCard> {
  bool _diffOpen = false;
  bool _builderOpen = false;
  String? _statusMessage;

  void _restoreGroup(ShellPresetDiffGroup group) {
    final preset = widget.activePreset;
    switch (group) {
      case ShellPresetDiffGroup.appearance:
        kitStyle.choose(KitStyle.byId(preset.look));
        kitSurfaceMode.value = null;
        kitPanelStyle.value = null;
        kitWidgetStyle.value = null;
        kitGlassFrost.value = KitGlassFrostNotifier.defaultValue;
        kitGlassFollowSystem.value = false;
        kitGlassRefraction.value = 1.0;
        kitGlassRim.value = 1.0;
        kitGlassBlur.value = 1.0;
        kitGlassSurfaces.clearAll();
      case ShellPresetDiffGroup.bar:
        shellSurfaceRuntime.setBarMode(KitBarMode.parse(preset.barMode));
        unawaited(
          ref
              .read(barSettingsProvider.notifier)
              .save((s) => s.withLayout(preset.bar)),
        );
      case ShellPresetDiffGroup.dock:
        if (preset.dockVisible != null) {
          kitDockEnabled.value = preset.dockVisible!;
        }
        shellSurfaceRuntime.dockRuntime().apply(preset.dock);
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final dark = theme.brightness == Brightness.dark;
    final ink = theme.colors.textPrimary;
    final preset = widget.activePreset;
    final activeJsShell = shellScriptManager.activeShellId;
    final diff = liveShellPresetDiff(preset, widget.settings);
    final presetName = preset.group == ShellPresetGroup.user
        ? preset.label
        : kitTr(context, preset.label);
    final activeTitle = activeJsShell != null
        ? (zh ? '风格包：$activeJsShell' : 'Style Pack: $activeJsShell')
        : (diff.isModified
              ? (zh ? '当前：$presetName' : 'Current: $presetName')
              : (zh
                    ? '当前：$presetName（跟随预设）'
                    : 'Current: $presetName (Preset Default)'));

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(
          color: ink.withValues(alpha: dark ? 0.048 : 0.036),
          borderRadius: BorderRadius.circular(style.corner(13)),
          border: Border.all(
            color: ink.withValues(alpha: dark ? 0.09 : 0.10),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      KitSettingsStatusPill(
                        label: activeTitle,
                        dotColor: accent,
                      ),
                      if (diff.isModified)
                        KitSettingsStatusPill(
                          label: zh
                              ? '已微调 ${diff.count} 项'
                              : '${diff.count} customized',
                          icon: _diffOpen
                              ? Icons.expand_less_rounded
                              : Icons.tune_rounded,
                          dotColor: const Color(0xffff9f0a),
                          highlighted: true,
                          onTap: () => setState(() {
                            _diffOpen = !_diffOpen;
                            if (_diffOpen) _builderOpen = false;
                          }),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                KitSettingsButton(
                  label: zh ? '另存为我的风格' : 'Save as My Style',
                  icon: Icons.bookmark_add_outlined,
                  primary: !_builderOpen,
                  onTap: () => setState(() {
                    _builderOpen = !_builderOpen;
                    if (_builderOpen) _diffOpen = false;
                  }),
                ),
              ],
            ),
            if (_statusMessage != null) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                _statusMessage!,
                style: KitSettingsType.note(context, color: accent),
              ),
            ],
            if (_diffOpen && diff.isModified) ...<Widget>[
              const SizedBox(height: 12),
              _LiveDiffInspector(
                diff: diff,
                onRestoreGroup: _restoreGroup,
                onRestoreAll: () {
                  applyShellPreset(ref, preset, fresh: true);
                  setState(() {
                    _diffOpen = false;
                    _statusMessage = zh
                        ? '已恢复「$presetName」默认配置。'
                        : 'Restored "$presetName" defaults.';
                  });
                },
              ),
            ],
            if (_builderOpen) ...<Widget>[
              const SizedBox(height: 12),
              CustomPresetBuilderSheet(
                basePreset: preset,
                settings: widget.settings,
                onSaved: (message) => setState(() {
                  _builderOpen = false;
                  _statusMessage = message;
                }),
                onCancel: () => setState(() => _builderOpen = false),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _LiveDiffInspector extends StatelessWidget {
  const _LiveDiffInspector({
    required this.diff,
    required this.onRestoreGroup,
    required this.onRestoreAll,
  });

  final ShellPresetDiffSummary diff;
  final ValueChanged<ShellPresetDiffGroup> onRestoreGroup;
  final VoidCallback onRestoreAll;

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    final dark = theme.brightness == Brightness.dark;

    String groupLabel(ShellPresetDiffGroup g) => switch (g) {
      ShellPresetDiffGroup.appearance => zh ? '外观与材质' : 'Appearance',
      ShellPresetDiffGroup.bar => zh ? '状态栏与桌面' : 'Status Bar',
      ShellPresetDiffGroup.dock => zh ? '程序坞' : 'Dock',
    };

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: ink.withValues(alpha: dark ? 0.04 : 0.03),
        borderRadius: BorderRadius.circular(style.corner(10)),
        border: Border.all(color: ink.withValues(alpha: 0.09)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  zh
                      ? '与当前预设的差异（共 ${diff.count} 项）'
                      : 'Changes from preset (${diff.count} items)',
                  style: KitSettingsType.sectionTitle(context),
                ),
              ),
              KitSettingsButton(
                label: zh ? '全部还原' : 'Restore All',
                icon: Icons.restart_alt_rounded,
                onTap: onRestoreAll,
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (final group in ShellPresetDiffGroup.values)
            if (diff.byGroup(group) case final entries when entries.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    SizedBox(
                      width: 94,
                      child: Text(
                        groupLabel(group),
                        style: KitSettingsType.caption(
                          context,
                          color: theme.colors.textPrimary,
                        ).copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                    Expanded(
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: <Widget>[
                          for (final item in entries)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: ink.withValues(alpha: 0.07),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                item.displayLabel(chinese: zh),
                                style: KitSettingsType.note(
                                  context,
                                  color: theme.colors.textPrimary,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Pressable(
                      onTap: () => onRestoreGroup(group),
                      scale: 0.96,
                      child: Text(
                        zh ? '还原此组' : 'Restore',
                        style: KitSettingsType.caption(
                          context,
                          color: style.accent(theme),
                        ).copyWith(fontWeight: FontWeight.w500),
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}
