import 'package:denial_design/kit_icons.dart';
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
import 'package:denial_module_engine/kit_presets.dart'
    show kitPreset, kitPresets;
import 'package:denial_module_engine/shell_preset.dart';
import 'package:denial_module_engine/shell_surface_runtime.dart'
    show shellSurfaceRuntime;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_preferences.dart';
import '../bar_settings.dart';
import 'shell_preset_builder_card.dart';

/// Unified Desktop Presets gallery with rich visual thumbnails, built-in
/// baselines, user presets, and full from-scratch creation/editing.
class ShellPersonaSwitcherCard extends ConsumerStatefulWidget {
  const ShellPersonaSwitcherCard({super.key});

  @override
  ConsumerState<ShellPersonaSwitcherCard> createState() =>
      _ShellPersonaSwitcherCardState();
}

class _ShellPersonaSwitcherCardState
    extends ConsumerState<ShellPersonaSwitcherCard> {
  bool _builderOpen = false;
  ShellPreset? _editingPreset;

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    kitPreset.addListener(_changed);
    kitPresets.addListener(_changed);
    kitStyle.addListener(_changed);
  }

  @override
  void dispose() {
    kitPreset.removeListener(_changed);
    kitPresets.removeListener(_changed);
    kitStyle.removeListener(_changed);
    super.dispose();
  }

  String _shortLabel(ShellPreset preset, bool zh) => switch (preset.id) {
    'mac' => 'macOS',
    'taskbar' => 'Windows 11',
    'omarchy' => 'Omarchy',
    'capsule' => zh ? '悬浮胶囊' : 'Capsule',
    'material' => 'Dux / Material',
    _ => preset.label,
  };

  void _selectPreset(ShellPreset target, bool zh) {
    final prev = ShellPreset.byId(kitPreset.value);
    if (prev.id == target.id) return;
    applyShellPreset(ref, target);
    kitSettingsContext.update(activePresetId: target.id);
    kitSettingsUndo.push(
      KitSettingsUndoAction(
        id: 'preset:${target.id}',
        label: 'Switched preset to ${_shortLabel(target, false)}',
        zhLabel: '已切换预设：${_shortLabel(target, true)}',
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

  void _updateUserPreset(ShellPreset target) {
    final settings = ref.read(barSettingsProvider).value;
    final dockLayout = shellSurfaceRuntime.dockRuntime().layout;
    final updated = ShellPreset(
      id: target.id,
      label: target.label,
      group: ShellPresetGroup.user,
      look: kitStyle.chosen,
      barMode: shellSurfaceRuntime.barMode.key,
      dockVisible: kitDockEnabled.value,
      bar: settings?.layoutJson() ?? target.bar,
      dock: dockLayout != null && dockLayout.isNotEmpty
          ? dockLayout
          : target.dock,
      settingsBlueprint: target.settingsBlueprint,
    );
    kitPresets.save(updated, keepMemory: false);
  }

  void _deleteUserPreset(ShellPreset target) {
    final wasActive = kitPreset.value == target.id;
    if (_editingPreset?.id == target.id) {
      _builderOpen = false;
      _editingPreset = null;
    }
    kitPresets.remove(target.id);
    if (wasActive) {
      applyShellPreset(ref, ShellPreset.mac);
      kitSettingsContext.update(activePresetId: ShellPreset.mac.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final p = KitSettingsThemePalette.of(context);
    final activeId = kitPreset.value;
    final userPresets = kitPresets.value;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  zh ? '内置预设' : 'Built-in Presets',
                  style: KitSettingsType.sectionTitle(
                    context,
                  ).copyWith(color: p.textSecondary),
                ),
              ),
              Pressable(
                onTap: () => setState(() {
                  if (_builderOpen && _editingPreset == null) {
                    _builderOpen = false;
                  } else {
                    _editingPreset = null;
                    _builderOpen = true;
                  }
                }),
                scale: 0.96,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 3,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(
                        _builderOpen && _editingPreset == null
                            ? KitIcons.xmark
                            : KitIcons.plus,
                        size: 12,
                        color: p.accent,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _builderOpen && _editingPreset == null
                            ? (zh ? '收起' : 'Close')
                            : (zh ? '新建预设' : 'New Preset'),
                        style: KitTypography.caption.copyWith(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: p.accent,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Pressable(
                onTap: () => openKitSettingsPage('profiles'),
                scale: 0.96,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 3,
                  ),
                  child: Text(
                    zh ? '导入 / 导出' : 'Import / Export',
                    style: KitTypography.caption.copyWith(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: p.textSecondary,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.only(bottom: p.sectionGap),
          child: Wrap(
            spacing: 12,
            runSpacing: 12,
            children: <Widget>[
              for (final preset in ShellPreset.all)
                _PresetTile(
                  preset: preset,
                  label: _shortLabel(preset, zh),
                  selected: activeId == preset.id,
                  palette: p,
                  onTap: () => _selectPreset(preset, zh),
                ),
            ],
          ),
        ),
        if (_builderOpen)
          ShellPresetBuilderCard(
            key: ValueKey<String>(_editingPreset?.id ?? '__new__'),
            editing: _editingPreset,
            onCancel: () => setState(() {
              _builderOpen = false;
              _editingPreset = null;
            }),
            onSaved: (saved) {
              kitSettingsContext.update(activePresetId: saved.id);
              setState(() {
                _builderOpen = false;
                _editingPreset = null;
              });
            },
          ),
        if (userPresets.isNotEmpty) ...<Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 2, 4, 10),
            child: Text(
              zh ? '我的预设' : 'Custom Presets',
              style: KitSettingsType.sectionTitle(
                context,
              ).copyWith(color: p.textSecondary),
            ),
          ),
          Padding(
            padding: EdgeInsets.only(bottom: p.sectionGap),
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              children: <Widget>[
                for (final preset in userPresets)
                  _PresetTile(
                    preset: preset,
                    label: preset.label,
                    selected: activeId == preset.id,
                    palette: p,
                    onTap: () => _selectPreset(preset, zh),
                    onEdit: () => setState(() {
                      _editingPreset = preset;
                      _builderOpen = true;
                    }),
                    onUpdate: activeId == preset.id
                        ? () => _updateUserPreset(preset)
                        : null,
                    onDelete: () => _deleteUserPreset(preset),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _PresetTile extends StatelessWidget {
  const _PresetTile({
    required this.preset,
    required this.label,
    required this.selected,
    required this.palette,
    required this.onTap,
    this.onEdit,
    this.onUpdate,
    this.onDelete,
  });

  final ShellPreset preset;
  final String label;
  final bool selected;
  final KitSettingsThemePalette palette;
  final VoidCallback onTap;
  final VoidCallback? onEdit;
  final VoidCallback? onUpdate;
  final VoidCallback? onDelete;

  List<Color> _backdropGradient() => switch (preset.look) {
    'mac' => const <Color>[Color(0xFF1F2B4D), Color(0xFF47376E)],
    'windows' => const <Color>[Color(0xFF163D6E), Color(0xFF2874B8)],
    'gnome' => const <Color>[Color(0xFF1E4C6E), Color(0xFF3A7B99)],
    'omarchy' => const <Color>[Color(0xFF15181E), Color(0xFF262B35)],
    'noctalia' => const <Color>[Color(0xFF1E223B), Color(0xFF3A3566)],
    'material' => const <Color>[Color(0xFF2B354B), Color(0xFF535D7B)],
    _ => const <Color>[Color(0xFF24344A), Color(0xFF435975)],
  };

  @override
  Widget build(BuildContext context) {
    final showsTopBar = preset.barMode != 'hidden';
    final barPos = preset.bar['position']?.toString() ?? 'top';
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
    final outerR = sharp ? 2.0 : palette.cardRadius;

    return Pressable(
      onTap: onTap,
      scale: 0.985,
      semanticLabel: label,
      semanticSelected: selected,
      shape: BorderRadius.circular(outerR),
      child: SizedBox(
        width: 146,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Container(
              height: 86,
              padding: const EdgeInsets.all(2.5),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(outerR),
                border: Border.all(
                  color: selected ? palette.accent : palette.hairlineStrong,
                  width: selected ? 2.0 : 0.85,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(
                  sharp ? 0 : (outerR - 2.5).clamp(2.0, 20.0),
                ),
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: _backdropGradient(),
                    ),
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: <Widget>[
                      // Miniature window
                      Center(
                        child: Container(
                          width: 82,
                          height: 40,
                          decoration: BoxDecoration(
                            color: const Color(0xECFFFFFF),
                            borderRadius: BorderRadius.circular(sharp ? 0 : 4.5),
                            border: frameStyle == KitWindowFrameStyle.omarchy
                                ? Border.all(color: palette.accent, width: 1.2)
                                : null,
                          ),
                          child: Align(
                            alignment: Alignment.topCenter,
                            child: Container(
                              height: 9,
                              padding: const EdgeInsets.symmetric(horizontal: 4),
                              decoration: BoxDecoration(
                                color: const Color(0x16000000),
                                borderRadius: BorderRadius.vertical(
                                  top: Radius.circular(sharp ? 0 : 4.5),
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
                                        : const Color(0x88555555),
                                  ),
                                  const SizedBox(width: 2.5),
                                  _miniDot(
                                    frameStyle == KitWindowFrameStyle.macos
                                        ? const Color(0xFFFEBC2E)
                                        : const Color(0x88555555),
                                  ),
                                  const SizedBox(width: 2.5),
                                  _miniDot(
                                    frameStyle == KitWindowFrameStyle.macos
                                        ? const Color(0xFF28C840)
                                        : const Color(0x88555555),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (showsTopBar && barPos == 'top')
                        Align(
                          alignment: Alignment.topCenter,
                          child: Container(
                            height: 9,
                            margin: EdgeInsets.fromLTRB(
                              isFloatingBar ? 8 : 0,
                              isFloatingBar ? 4 : 0,
                              isFloatingBar ? 8 : 0,
                              0,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xB8101218),
                              borderRadius: BorderRadius.circular(
                                sharp ? 0 : (isFloatingBar ? 4.5 : 0),
                              ),
                            ),
                            child: hasIsland
                                ? Center(
                                    child: Container(
                                      width: 20,
                                      height: 5,
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF000000),
                                        borderRadius: BorderRadius.circular(3),
                                      ),
                                    ),
                                  )
                                : null,
                          ),
                        ),
                      if (dockVisible)
                        Align(
                          alignment: Alignment.bottomCenter,
                          child: Container(
                            height: isBottomTaskbar ? 11 : 10,
                            width: isBottomTaskbar ? double.infinity : 58,
                            margin: EdgeInsets.only(
                              bottom: isBottomTaskbar ? 0 : 5,
                            ),
                            decoration: BoxDecoration(
                              color: isBottomTaskbar
                                  ? const Color(0xDCFFFFFF)
                                  : const Color(0xBAFFFFFF),
                              borderRadius: BorderRadius.circular(
                                sharp || isBottomTaskbar ? 0 : 5,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: onDelete == null
                        ? TextAlign.center
                        : TextAlign.left,
                    style: KitTypography.caption.copyWith(
                      fontSize: 12,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: selected ? palette.accent : palette.textPrimary,
                    ),
                  ),
                ),
                if (onEdit != null)
                  Pressable(
                    onTap: onEdit,
                    scale: Pressable.small,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 4),
                      child: Icon(
                        KitIcons.sliderHorizontal3,
                        size: 13,
                        color: palette.textSecondary,
                      ),
                    ),
                  ),
                if (onUpdate != null)
                  Pressable(
                    onTap: onUpdate,
                    scale: Pressable.small,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 4),
                      child: Icon(
                        KitIcons.checkmark,
                        size: 13,
                        color: palette.accent,
                      ),
                    ),
                  ),
                if (onDelete != null)
                  Pressable(
                    onTap: onDelete,
                    scale: Pressable.small,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 4),
                      child: Icon(
                        KitIcons.xmark,
                        size: 12.5,
                        color: palette.textTertiary,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _miniDot(Color c) => Container(
    width: 3.5,
    height: 3.5,
    decoration: BoxDecoration(color: c, shape: BoxShape.circle),
  );
}
