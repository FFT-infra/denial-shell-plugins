import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_settings.dart'
    show
        KitSettingsThemePalette,
        KitSettingsUndoAction,
        kitSettingsContext,
        kitSettingsUndo,
        openKitSettingsPage;
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_design/kit_window_frame_spec.dart';
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:denial_module_engine/shell_preset.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_preferences.dart';
import '../launcher/omni_launcher_models.dart';

/// Top-of-Settings visual Desktop Persona Quick Switcher.
///
/// Surfaces all curated flagship Personas with miniature layout wireframes,
/// 1-click atomic switching backed by `kitSettingsUndo` (`Ctrl+Z`), and a live
/// self-explanatory readout of active window frame, launcher skin, and chrome.
class ShellPersonaSwitcherCard extends ConsumerStatefulWidget {
  const ShellPersonaSwitcherCard({super.key});

  @override
  ConsumerState<ShellPersonaSwitcherCard> createState() =>
      _ShellPersonaSwitcherCardState();
}

class _ShellPersonaSwitcherCardState
    extends ConsumerState<ShellPersonaSwitcherCard> {
  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    kitPreset.addListener(_changed);
    kitStyle.addListener(_changed);
    kitOmniLauncherSkin.addListener(_changed);
  }

  @override
  void dispose() {
    kitPreset.removeListener(_changed);
    kitStyle.removeListener(_changed);
    kitOmniLauncherSkin.removeListener(_changed);
    super.dispose();
  }

  String _shortLabel(ShellPreset preset, bool zh) => switch (preset.id) {
    'mac' => 'macOS',
    'taskbar' => 'Windows 11',
    'omarchy' => 'Omarchy',
    'capsule' => zh ? '悬浮胶囊' : 'Capsule',
    'material' => 'Material',
    _ => preset.label,
  };

  String _frameStyleLabel(KitWindowFrameStyle frameStyle, bool zh) =>
      switch (frameStyle) {
        KitWindowFrameStyle.macos => zh ? '左上红黄绿交通灯' : 'Left traffic lights',
        KitWindowFrameStyle.windows => zh ? '右上 Fluent 按钮' : 'Fluent caption bar',
        KitWindowFrameStyle.omarchy => zh ? '极简高对比平铺框' : 'Sharp tiling border',
      };

  String _launcherSkinLabel(OmniLauncherSkin skin, bool zh) => switch (skin) {
    OmniLauncherSkin.spotlight => 'Spotlight',
    OmniLauncherSkin.fluent => 'Fluent',
    OmniLauncherSkin.terminal => zh ? '极简终端' : 'Terminal',
    OmniLauncherSkin.bento => 'Bento',
    OmniLauncherSkin.grid => zh ? '网格' : 'Grid',
  };

  void _selectPersona(ShellPreset target, bool zh) {
    final prev = ShellPreset.byId(kitPreset.value);
    if (prev.id == target.id) return;
    applyShellPreset(ref, target);
    kitSettingsContext.update(activePresetId: target.id);
    kitSettingsUndo.push(
      KitSettingsUndoAction(
        id: 'persona:${target.id}',
        label: 'Switched persona to ${_shortLabel(target, false)}',
        zhLabel: '已切换桌面人格为 ${_shortLabel(target, true)}',
        undo: () {
          applyShellPreset(ref, prev);
          kitSettingsContext.update(activePresetId: prev.id);
        },
        redo: () {
          applyShellPreset(ref, target);
          kitSettingsContext.update(activePresetId: target.id);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final p = KitSettingsThemePalette.of(context);
    final activeId = kitPreset.value;
    final activeLook = kitStyle.value;
    final activeFrame = resolveKitWindowFrameStyle(activeLook.archetype);
    final activeSkin = resolveOmniLauncherSkin(
      configuredSkin: kitOmniLauncherSkin.value,
      archetypeName: activeLook.archetype.name,
      presetId: activeId,
    );

    return KitSettingsSection(
      title: zh ? '桌面人格快切' : 'Desktop Persona',
      note: zh
          ? '一键联动切换顶栏/任务栏、窗口标题栏、控制中心与启动器皮肤，支持 8 秒内 Ctrl+Z 撤销。'
          : 'Switch bar/taskbar, window frames, control center, and launcher skin together. Undoable via Ctrl+Z.',
      trailing: Pressable(
        onTap: () => openKitSettingsPage('profiles'),
        scale: 0.96,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          child: Text(
            zh ? '备份与导入' : 'Backup & Import',
            style: KitTypography.caption.copyWith(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: p.accent,
            ),
          ),
        ),
      ),
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  for (final preset in ShellPreset.all)
                    _PersonaTile(
                      preset: preset,
                      label: _shortLabel(preset, zh),
                      selected: activeId == preset.id,
                      palette: p,
                      onTap: () => _selectPersona(preset, zh),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: p.cardElevatedBg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: p.hairline, width: 0.8),
                ),
                child: Text(
                  zh
                      ? '当前联动：窗口框 ${_frameStyleLabel(activeFrame, true)} / 启动器 ${_launcherSkinLabel(activeSkin, true)}'
                      : 'Active stack: Frame ${_frameStyleLabel(activeFrame, false)} / Launcher ${_launcherSkinLabel(activeSkin, false)}',
                  style: KitTypography.caption.copyWith(
                    fontSize: 11.5,
                    color: p.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PersonaTile extends StatelessWidget {
  const _PersonaTile({
    required this.preset,
    required this.label,
    required this.selected,
    required this.palette,
    required this.onTap,
  });

  final ShellPreset preset;
  final String label;
  final bool selected;
  final KitSettingsThemePalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final showsTopBar = preset.barMode != 'hidden';
    final isFloatingBar = preset.bar['shape'] == 'floating';
    final centerList = preset.bar['center'];
    final hasIsland =
        centerList is List && centerList.any((e) => e.toString() == 'island');
    final dockVisible = preset.dockVisible ?? true;
    final isBottomTaskbar = preset.dock['shape'] == 'bar';
    final frameStyle = resolveKitWindowFrameStyle(
      KitStyle.byId(preset.look).archetype,
    );
    final sharp = (preset.bar['cornerRadius'] as num?)?.toDouble() == 0;
    final tileRadius = sharp ? 4.0 : 9.0;

    return Pressable(
      onTap: onTap,
      semanticLabel: label,
      semanticSelected: selected,
      shape: BorderRadius.circular(tileRadius),
      child: Container(
        width: 112,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: selected
              ? palette.accent.withValues(alpha: 0.14)
              : palette.cardElevatedBg,
          borderRadius: BorderRadius.circular(tileRadius),
          border: Border.all(
            color: selected ? palette.accent : palette.hairline,
            width: selected ? 1.5 : 0.9,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // Miniature live desktop schematic
            Container(
              height: 54,
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: palette.canvasBg,
                borderRadius: BorderRadius.circular(sharp ? 2 : 5),
                border: Border.all(color: palette.hairline, width: 0.7),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  if (showsTopBar)
                    Container(
                      height: 6,
                      margin: EdgeInsets.symmetric(
                        horizontal: isFloatingBar ? 6 : 0,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? palette.accent.withValues(alpha: 0.55)
                            : palette.textSecondary.withValues(alpha: 0.30),
                        borderRadius: BorderRadius.circular(
                          sharp ? 0 : (isFloatingBar ? 3 : 1.5),
                        ),
                      ),
                      child: hasIsland
                          ? Center(
                              child: Container(
                                width: 16,
                                height: 4,
                                decoration: BoxDecoration(
                                  color: palette.textPrimary,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                            )
                          : null,
                    )
                  else
                    const SizedBox(height: 2),
                  // Miniature window frame preview
                  Container(
                    height: 22,
                    margin: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: palette.cardBg,
                      borderRadius: BorderRadius.circular(sharp ? 0 : 3),
                      border: Border.all(
                        color: frameStyle == KitWindowFrameStyle.omarchy
                            ? palette.accent.withValues(alpha: 0.85)
                            : palette.hairlineStrong,
                        width: 0.8,
                      ),
                    ),
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: Container(
                        height: 6,
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        decoration: BoxDecoration(
                          color: palette.textSecondary.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.vertical(
                            top: Radius.circular(sharp ? 0 : 2),
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment:
                              frameStyle == KitWindowFrameStyle.macos
                              ? MainAxisAlignment.start
                              : MainAxisAlignment.end,
                          children: <Widget>[
                            _miniDot(
                              frameStyle == KitWindowFrameStyle.macos
                                  ? const Color(0xFFFF5F57)
                                  : palette.textSecondary.withValues(alpha: 0.5),
                            ),
                            const SizedBox(width: 2),
                            _miniDot(
                              frameStyle == KitWindowFrameStyle.macos
                                  ? const Color(0xFFFEBC2E)
                                  : palette.textSecondary.withValues(alpha: 0.5),
                            ),
                            const SizedBox(width: 2),
                            _miniDot(
                              frameStyle == KitWindowFrameStyle.macos
                                  ? const Color(0xFF28C840)
                                  : palette.textSecondary.withValues(alpha: 0.5),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (dockVisible)
                    Container(
                      height: isBottomTaskbar ? 7 : 6,
                      width: isBottomTaskbar ? double.infinity : 44,
                      decoration: BoxDecoration(
                        color: selected
                            ? palette.accent.withValues(alpha: 0.60)
                            : palette.textSecondary.withValues(alpha: 0.36),
                        borderRadius: BorderRadius.circular(
                          isBottomTaskbar ? 1 : 3,
                        ),
                      ),
                    )
                  else
                    const SizedBox(height: 4),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: KitTypography.caption.copyWith(
                fontSize: 11.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? palette.accent : palette.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _miniDot(Color c) => Container(
    width: 3,
    height: 3,
    decoration: BoxDecoration(color: c, shape: BoxShape.circle),
  );
}
