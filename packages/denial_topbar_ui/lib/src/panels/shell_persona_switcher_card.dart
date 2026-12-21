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
import 'package:denial_module_engine/desktop_pack_loader.dart'
    show
        DesktopPackBundle,
        deleteDesktopPackDirectory,
        desktopPackRuntime,
        readDesktopPackSlotRecipe;
import 'package:denial_module_engine/kit_module_schema.dart'
    show shellNativeExtensions;
import 'package:denial_module_engine/kit_presets.dart'
    show kitPreset, kitPresets;
import 'package:denial_module_engine/shell_preset.dart';
import 'package:denial_module_engine/shell_surface_manifest.dart'
    show ShellSurfaceLengthMode;
import 'package:denial_module_engine/shell_surface_runtime.dart'
    show shellSurfaceRuntime;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_preferences.dart';
import '../bar_settings.dart';
import 'shell_preset_builder_card.dart';

/// Unified Desktop Styles gallery with high-fidelity miniature desktop previews
/// shared across both Official Styles and My Styles, responsive 4-column grid,
/// and inline 5-slot orthogonal Composer.
class ShellPersonaSwitcherCard extends ConsumerStatefulWidget {
  const ShellPersonaSwitcherCard({super.key});

  @override
  ConsumerState<ShellPersonaSwitcherCard> createState() =>
      _ShellPersonaSwitcherCardState();
}

class _ShellPersonaSwitcherCardState
    extends ConsumerState<ShellPersonaSwitcherCard> {
  final GlobalKey _builderKey = GlobalKey(debugLabel: 'style-composer');
  bool _builderOpen = false;
  ShellPreset? _editingPreset;
  DesktopPackBundle? _editingPack;
  String? _confirmDeleteId;

  void _changed() {
    if (mounted) setState(() {});
  }

  void _scrollBuilderIntoView() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _builderKey.currentContext;
      if (ctx != null && mounted) {
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          alignment: 0.08,
        );
      }
    });
  }

  void _onPresetBuiltinChanged(String _) => _changed();

  @override
  void initState() {
    super.initState();
    kitPreset.addListener(_changed);
    kitPresets.addListener(_changed);
    kitStyle.addListener(_changed);
    desktopPackRuntime.addListener(_changed);
    shellNativeExtensions.addListener(_changed);
    ShellPreset.addBuiltinChangedListener(_onPresetBuiltinChanged);
  }

  @override
  void dispose() {
    kitPreset.removeListener(_changed);
    kitPresets.removeListener(_changed);
    kitStyle.removeListener(_changed);
    desktopPackRuntime.removeListener(_changed);
    shellNativeExtensions.removeListener(_changed);
    ShellPreset.removeBuiltinChangedListener(_onPresetBuiltinChanged);
    super.dispose();
  }

  String _shortLabel(ShellPreset preset, bool zh) => switch (preset.id) {
    'mac' => 'macOS',
    'taskbar' => 'Windows 11',
    'gnome' => 'GNOME',
    'plasma' => 'KDE Plasma',
    'cosmic' => 'COSMIC',
    'omarchy' => 'Omarchy',
    'capsule' => 'Noctalia',
    'material' => zh ? '动态配色' : 'Material',
    _ => preset.label,
  };

  List<ShellPreset> _builtinPresets() {
    final byId = <String, ShellPreset>{
      for (final p in ShellPreset.all) p.id: p,
    };
    for (final p in ShellPreset.registeredBuiltins) {
      byId[p.id] = p;
    }
    return byId.values.toList(growable: false);
  }

  void _selectPreset(ShellPreset target, bool zh) {
    final prevPack = desktopPackRuntime.activePack;
    final prev = ShellPreset.byId(kitPreset.value);
    if (prevPack == null && prev.id == target.id) return;
    setState(() => _confirmDeleteId = null);
    applyShellPreset(ref, target);
    kitSettingsContext.update(activePresetId: target.id);
    kitSettingsUndo.push(
      KitSettingsUndoAction(
        id: 'preset:${target.id}',
        label: 'Switched style to ${_shortLabel(target, false)}',
        zhLabel: '已切换风格：${_shortLabel(target, true)}',
        undo: () {
          if (prevPack != null) {
            desktopPackRuntime.activate(prevPack, persist: true);
          } else {
            applyShellPreset(ref, prev);
            kitSettingsContext.update(activePresetId: prev.id);
          }
        },
        redo: () {
          applyShellPreset(ref, target);
          kitSettingsContext.update(activePresetId: target.id);
        },
      ),
    );
  }

  void _selectDesktopPack(DesktopPackBundle pack, bool zh) {
    final prevPack = desktopPackRuntime.activePack;
    final prevPreset = ShellPreset.byId(kitPreset.value);
    if (prevPack?.id == pack.id) return;
    setState(() => _confirmDeleteId = null);
    desktopPackRuntime.activate(pack, persist: true);
    kitSettingsUndo.push(
      KitSettingsUndoAction(
        id: 'pack:${pack.id}',
        label: 'Activated style "${pack.name}"',
        zhLabel: '已启用风格「${pack.zhName}」',
        undo: () {
          if (prevPack != null) {
            desktopPackRuntime.activate(prevPack, persist: true);
          } else {
            applyShellPreset(ref, prevPreset);
            kitSettingsContext.update(activePresetId: prevPreset.id);
          }
        },
        redo: () => desktopPackRuntime.activate(pack, persist: true),
      ),
    );
  }

  void _deleteDesktopPack(DesktopPackBundle pack) {
    if (_confirmDeleteId != pack.id) {
      setState(() => _confirmDeleteId = pack.id);
      return;
    }
    final wasActive = desktopPackRuntime.activePackId == pack.id;
    setState(() {
      _confirmDeleteId = null;
      if (_editingPack?.id == pack.id) {
        _builderOpen = false;
        _editingPack = null;
      }
    });
    deleteDesktopPackDirectory(pack);
    if (wasActive) {
      applyShellPreset(ref, ShellPreset.mac);
      kitSettingsContext.update(activePresetId: ShellPreset.mac.id);
    }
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
    if (_confirmDeleteId != target.id) {
      setState(() => _confirmDeleteId = target.id);
      return;
    }
    final wasActive = kitPreset.value == target.id;
    setState(() {
      _confirmDeleteId = null;
      if (_editingPreset?.id == target.id) {
        _builderOpen = false;
        _editingPreset = null;
      }
    });
    kitPresets.remove(target.id);
    if (wasActive) {
      applyShellPreset(ref, ShellPreset.mac);
      kitSettingsContext.update(activePresetId: ShellPreset.mac.id);
    }
  }

  Widget _responsiveGrid({
    required List<Widget> Function(double tileWidth) buildChildren,
  }) => LayoutBuilder(
    builder: (context, constraints) {
      final avail = constraints.maxWidth.isFinite ? constraints.maxWidth : 620.0;
      const spacing = 12.0;
      final cols = avail >= 560 ? 4 : (avail >= 400 ? 3 : 2);
      final tileW = ((avail - spacing * (cols - 1)) / cols)
          .clamp(124.0, 220.0)
          .toDouble();
      return Wrap(
        spacing: spacing,
        runSpacing: 14,
        children: buildChildren(tileW),
      );
    },
  );

  Widget _buildMyStylesSection(
    BuildContext context, {
    required bool zh,
    required KitSettingsThemePalette palette,
    required List<DesktopPackBundle> packs,
    required String? activePackId,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 2, 4, 10),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                zh ? '我的风格' : 'My Styles',
                style: KitSettingsType.sectionTitle(
                  context,
                ).copyWith(color: palette.textSecondary),
              ),
            ),
            Pressable(
              onTap: () => openKitSettingsPage('profiles'),
              scale: 0.96,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                child: Text(
                  zh ? '槽位混搭 / 克隆' : 'Mix & Clone',
                  style: KitTypography.caption.copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: palette.accent,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      Padding(
        padding: EdgeInsets.only(bottom: palette.sectionGap),
        child: _responsiveGrid(
          buildChildren: (tileW) => <Widget>[
            for (final pack in packs)
              _StyleCard(
                width: tileW,
                label: zh ? pack.zhName : pack.name,
                badge: pack.overridesBuiltin
                    ? (zh ? '覆盖官方' : 'Override')
                    : (pack.hasErrors ? (zh ? '配置错误' : 'Error') : null),
                badgeIsError: pack.hasErrors,
                selected: activePackId == pack.id,
                confirmingDelete: _confirmDeleteId == pack.id,
                zh: zh,
                palette: palette,
                spec: _MiniDesktopSpec.fromPack(pack, palette.accent),
                onTap: () => _selectDesktopPack(pack, zh),
                onEdit: readDesktopPackSlotRecipe(pack) != null
                    ? () {
                        setState(() {
                          _confirmDeleteId = null;
                          _editingPreset = null;
                          _editingPack = pack;
                          _builderOpen = true;
                        });
                        _scrollBuilderIntoView();
                      }
                    : null,
                onDelete: () => _deleteDesktopPack(pack),
              ),
          ],
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final p = KitSettingsThemePalette.of(context);
    final activeId = kitPreset.value;
    final activePackId = desktopPackRuntime.activePackId;
    final directoryPacks = desktopPackRuntime.fullPacks;
    final userPresets = kitPresets.value;
    final creatingNew =
        _builderOpen && _editingPreset == null && _editingPack == null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  zh ? '官方风格' : 'Official Styles',
                  style: KitSettingsType.sectionTitle(
                    context,
                  ).copyWith(color: p.textSecondary),
                ),
              ),
              Pressable(
                onTap: () {
                  final nextOpen = !creatingNew;
                  setState(() {
                    _confirmDeleteId = null;
                    _editingPreset = null;
                    _editingPack = null;
                    _builderOpen = nextOpen;
                  });
                  if (nextOpen) _scrollBuilderIntoView();
                },
                scale: 0.96,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: creatingNew
                        ? p.accent.withValues(alpha: 0.14)
                        : p.accent.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(
                        creatingNew ? KitIcons.xmark : KitIcons.plus,
                        size: 11.5,
                        color: p.accent,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        creatingNew
                            ? (zh ? '收起拼装器' : 'Close')
                            : (zh ? '新建风格' : 'New Style'),
                        style: KitTypography.caption.copyWith(
                          fontSize: 12,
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
                    zh ? '管理 / 备份' : 'Manage',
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
        if (creatingNew)
          Padding(
            key: _builderKey,
            padding: EdgeInsets.only(bottom: p.sectionGap),
            child: ShellPresetBuilderCard(
              key: const ValueKey<String>('__new__'),
              onCancel: () => setState(() => _builderOpen = false),
              onSaved: (saved) {
                kitSettingsContext.update(activePresetId: saved.id);
                setState(() => _builderOpen = false);
              },
              onPackSaved: (pack) {
                kitSettingsContext.update(activePresetId: pack.id);
                setState(() => _builderOpen = false);
              },
            ),
          ),
        Padding(
          padding: EdgeInsets.only(bottom: p.sectionGap),
          child: _responsiveGrid(
            buildChildren: (tileW) => <Widget>[
              for (final preset in _builtinPresets())
                _StyleCard(
                  width: tileW,
                  label: _shortLabel(preset, zh),
                  selected: activePackId == null && activeId == preset.id,
                  zh: zh,
                  palette: p,
                  spec: _MiniDesktopSpec.fromPreset(preset, p.accent),
                  onTap: () => _selectPreset(preset, zh),
                ),
            ],
          ),
        ),
        if (directoryPacks.isNotEmpty)
          _buildMyStylesSection(
            context,
            zh: zh,
            palette: p,
            packs: directoryPacks,
            activePackId: activePackId,
          ),
        if (_builderOpen && !creatingNew)
          Padding(
            key: _builderKey,
            padding: EdgeInsets.only(bottom: p.sectionGap),
            child: ShellPresetBuilderCard(
              key: ValueKey<String>(
                _editingPack?.id ?? _editingPreset?.id ?? '__edit__',
              ),
              editing: _editingPreset,
              editingPack: _editingPack,
              onCancel: () => setState(() {
                _builderOpen = false;
                _editingPreset = null;
                _editingPack = null;
              }),
              onSaved: (saved) {
                kitSettingsContext.update(activePresetId: saved.id);
                setState(() {
                  _builderOpen = false;
                  _editingPreset = null;
                  _editingPack = null;
                });
              },
              onPackSaved: (pack) {
                kitSettingsContext.update(activePresetId: pack.id);
                setState(() {
                  _builderOpen = false;
                  _editingPreset = null;
                  _editingPack = null;
                });
              },
            ),
          ),
        if (userPresets.isNotEmpty) ...<Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 2, 4, 10),
            child: Text(
              zh ? '其他风格' : 'Other Styles',
              style: KitSettingsType.sectionTitle(
                context,
              ).copyWith(color: p.textSecondary),
            ),
          ),
          Padding(
            padding: EdgeInsets.only(bottom: p.sectionGap),
            child: _responsiveGrid(
              buildChildren: (tileW) => <Widget>[
                for (final preset in userPresets)
                  _StyleCard(
                    width: tileW,
                    label: preset.label,
                    selected: activePackId == null && activeId == preset.id,
                    confirmingDelete: _confirmDeleteId == preset.id,
                    zh: zh,
                    palette: p,
                    spec: _MiniDesktopSpec.fromPreset(preset, p.accent),
                    onTap: () => _selectPreset(preset, zh),
                    onEdit: () {
                      setState(() {
                        _confirmDeleteId = null;
                        _editingPack = null;
                        _editingPreset = preset;
                        _builderOpen = true;
                      });
                      _scrollBuilderIntoView();
                    },
                    onUpdate: activePackId == null && activeId == preset.id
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

enum _MiniBarKind {
  none,
  macGlass,
  darkStrip,
  floatingCapsule,
  pillIslands,
  omarchyMono,
}

enum _MiniDockKind {
  none,
  macFloating,
  win11Centered,
  kdeLeftPanel,
  win7AeroOrb,
  gnomeDash,
  cosmicDock,
  materialPill,
}

enum _MiniWindowKind {
  macTraffic,
  win11Fluent,
  win7Aero,
  omarchyTiled,
  niriGradient,
  cosmicAccent,
  plasmaBreeze,
  standard,
}

/// Pure visual specification driving the unified high-fidelity miniature
/// desktop preview for both Official Styles and user directory styles.
class _MiniDesktopSpec {
  const _MiniDesktopSpec({
    required this.backdrop,
    required this.glow,
    required this.accent,
    required this.barKind,
    required this.hasIsland,
    required this.dockKind,
    required this.windowKind,
    required this.sharp,
    required this.darkWindow,
  });

  final List<Color> backdrop;
  final Color glow;
  final Color accent;
  final _MiniBarKind barKind;
  final bool hasIsland;
  final _MiniDockKind dockKind;
  final _MiniWindowKind windowKind;
  final bool sharp;
  final bool darkWindow;

  static (List<Color>, Color) _paletteForLook(String lookId, Color fallbackAccent) =>
      switch (lookId) {
        'mac' => (
          const <Color>[Color(0xFF1F2248), Color(0xFF53346D), Color(0xFFC06C84)],
          const Color(0x66FF9A8B),
        ),
        'windows' => (
          const <Color>[Color(0xFF0A2458), Color(0xFF1456B0), Color(0xFF38A5F2)],
          const Color(0x666AD4FF),
        ),
        'gnome' => (
          const <Color>[Color(0xFF172C46), Color(0xFF28557A), Color(0xFF3E849C)],
          const Color(0x5575C6E0),
        ),
        'plasma' => (
          const <Color>[Color(0xFF102A45), Color(0xFF1B5D8C), Color(0xFF2CA6A4)],
          const Color(0x554DE0C5),
        ),
        'cosmic' => (
          const <Color>[Color(0xFF162229), Color(0xFF1E4C52), Color(0xFF397D78)],
          const Color(0x55F4B860),
        ),
        'omarchy' => (
          const <Color>[Color(0xFF0E1117), Color(0xFF181D26), Color(0xFF232936)],
          const Color(0x4058A6FF),
        ),
        'noctalia' || 'capsule' => (
          const <Color>[Color(0xFF181938), Color(0xFF382C6B), Color(0xFF6B4E9B)],
          const Color(0x55C49BFF),
        ),
        'niri' => (
          const <Color>[Color(0xFF102028), Color(0xFF18363B), Color(0xFF28554E)],
          const Color(0x55A6E3A1),
        ),
        'material' || 'dms' => (
          const <Color>[Color(0xFF23283D), Color(0xFF3F486B), Color(0xFF7B7BA6)],
          const Color(0x55E2B7E8),
        ),
        _ => (
          <Color>[
            Color.lerp(const Color(0xFF122238), fallbackAccent, 0.25)!,
            Color.lerp(const Color(0xFF1E3B5C), fallbackAccent, 0.45)!,
            Color.lerp(const Color(0xFF2E547A), fallbackAccent, 0.55)!,
          ],
          fallbackAccent.withValues(alpha: 0.36),
        ),
      };

  factory _MiniDesktopSpec.fromPreset(ShellPreset preset, Color fallbackAccent) {
    final style = KitStyle.byId(preset.look);
    final frameSpec = style.windowFrame;
    final accent = Color(0xFF000000 | (style.look.accentRgb & 0x00FFFFFF));
    final (bg, glow) = _paletteForLook(preset.look, fallbackAccent);
    final showsBar = preset.barMode != 'hidden';
    final isIslandsBar = preset.bar['shape'] == 'islands';
    final isFloatingBar = preset.bar['shape'] == 'floating';
    final centerList = preset.bar['center'];
    final hasIsland =
        showsBar &&
        centerList is List &&
        centerList.any((e) => e.toString() == 'island');
    final dockVisible = preset.dockVisible ?? true;
    final isTaskbar = preset.dock['shape'] == 'bar';
    final sharp =
        preset.id == 'omarchy' ||
        (preset.bar['cornerRadius'] as num?)?.toDouble() == 0;

    final barKind = !showsBar
        ? _MiniBarKind.none
        : preset.id == 'omarchy'
        ? _MiniBarKind.omarchyMono
        : isIslandsBar
        ? _MiniBarKind.pillIslands
        : isFloatingBar
        ? _MiniBarKind.floatingCapsule
        : preset.id == 'mac'
        ? _MiniBarKind.macGlass
        : _MiniBarKind.darkStrip;

    final dockKind = !dockVisible
        ? _MiniDockKind.none
        : preset.id == 'taskbar'
        ? _MiniDockKind.win11Centered
        : preset.id == 'plasma'
        ? _MiniDockKind.kdeLeftPanel
        : isTaskbar
        ? _MiniDockKind.win11Centered
        : preset.id == 'gnome'
        ? _MiniDockKind.gnomeDash
        : preset.id == 'cosmic'
        ? _MiniDockKind.cosmicDock
        : preset.id == 'material'
        ? _MiniDockKind.materialPill
        : _MiniDockKind.macFloating;

    final windowKind = frameSpec.material == KitWindowFrameMaterial.aeroGlass
        ? _MiniWindowKind.win7Aero
        : frameSpec.darkActive.borderGradient != null
        ? _MiniWindowKind.niriGradient
        : preset.id == 'omarchy'
        ? _MiniWindowKind.omarchyTiled
        : preset.id == 'cosmic'
        ? _MiniWindowKind.cosmicAccent
        : preset.id == 'plasma'
        ? _MiniWindowKind.plasmaBreeze
        : frameSpec.buttonStyle == KitWindowButtonStyle.trafficLights
        ? _MiniWindowKind.macTraffic
        : preset.id == 'taskbar'
        ? _MiniWindowKind.win11Fluent
        : _MiniWindowKind.standard;

    return _MiniDesktopSpec(
      backdrop: bg,
      glow: glow,
      accent: accent,
      barKind: barKind,
      hasIsland: hasIsland,
      dockKind: dockKind,
      windowKind: windowKind,
      sharp: sharp,
      darkWindow:
          preset.id == 'omarchy' ||
          style.look.appearance == KitAppearance.dark,
    );
  }

  factory _MiniDesktopSpec.fromPack(
    DesktopPackBundle pack,
    Color fallbackAccent,
  ) {
    final recipe = readDesktopPackSlotRecipe(pack);
    final frameSpec = pack.windowFrame ?? pack.look?.windowFrame;
    final isAero = frameSpec?.material == KitWindowFrameMaterial.aeroGlass;
    final accent = pack.look != null
        ? Color(0xFF000000 | (pack.look!.accentRgb & 0x00FFFFFF))
        : fallbackAccent;
    final lookKey = recipe?.lookId ?? pack.look?.base ?? pack.look?.id ?? pack.id;
    final (bg, glow) = isAero
        ? (
            const <Color>[
              Color(0xFF0A3968),
              Color(0xFF1D74B8),
              Color(0xFF5DC4E8),
            ],
            const Color(0x70A8F0FF),
          )
        : _paletteForLook(lookKey, accent);

    final primaryBar = pack.manifest?.surfaceBySlot('primaryBar');
    final showsBar = primaryBar != null && primaryBar.enabled;
    final primaryDock = pack.manifest?.surfaceBySlot('primaryDock');
    final showsDock = primaryDock != null && primaryDock.enabled;
    final isFloatingBar =
        recipe?.barShape == 'floating' || recipe?.barShape == 'islands';
    final hasIsland =
        showsBar &&
        ((recipe?.includeIsland ?? false) ||
            pack.manifest?.surfaceBySlot('primaryIsland') != null);
    final isTaskbar =
        recipe?.dockKind == 'taskbar' ||
        primaryDock?.root.atomId == 'taskbar.surface' ||
        (primaryDock != null &&
            primaryDock.root.atomId != 'dock.surface' &&
            primaryDock.placement.lengthMode == ShellSurfaceLengthMode.full);
    final sharp =
        recipe?.cornerStyle == 'sharp' ||
        (pack.look != null && pack.look!.cornerScale <= 0.1);

    final barKind = !showsBar
        ? _MiniBarKind.none
        : sharp
        ? _MiniBarKind.omarchyMono
        : isFloatingBar
        ? _MiniBarKind.floatingCapsule
        : (lookKey == 'mac' ? _MiniBarKind.macGlass : _MiniBarKind.darkStrip);

    final dockKind = !showsDock
        ? _MiniDockKind.none
        : isAero
        ? _MiniDockKind.win7AeroOrb
        : isTaskbar
        ? _MiniDockKind.win11Centered
        : lookKey == 'gnome'
        ? _MiniDockKind.gnomeDash
        : lookKey == 'cosmic'
        ? _MiniDockKind.cosmicDock
        : _MiniDockKind.macFloating;

    final windowKind = isAero
        ? _MiniWindowKind.win7Aero
        : (recipe?.panelFamily == 'omarchy' || sharp)
        ? _MiniWindowKind.omarchyTiled
        : frameSpec?.buttonStyle == KitWindowButtonStyle.trafficLights
        ? _MiniWindowKind.macTraffic
        : isTaskbar
        ? _MiniWindowKind.win11Fluent
        : _MiniWindowKind.standard;

    return _MiniDesktopSpec(
      backdrop: bg,
      glow: glow,
      accent: accent,
      barKind: barKind,
      hasIsland: hasIsland,
      dockKind: dockKind,
      windowKind: windowKind,
      sharp: sharp,
      darkWindow: sharp && lookKey == 'omarchy',
    );
  }
}

class _StyleCard extends StatelessWidget {
  const _StyleCard({
    required this.width,
    required this.label,
    required this.selected,
    required this.zh,
    required this.palette,
    required this.spec,
    required this.onTap,
    this.badge,
    this.badgeIsError = false,
    this.confirmingDelete = false,
    this.onEdit,
    this.onUpdate,
    this.onDelete,
  });

  final double width;
  final String label;
  final String? badge;
  final bool badgeIsError;
  final bool selected;
  final bool confirmingDelete;
  final bool zh;
  final KitSettingsThemePalette palette;
  final _MiniDesktopSpec spec;
  final VoidCallback onTap;
  final VoidCallback? onEdit;
  final VoidCallback? onUpdate;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final previewH = (width * 0.60).clamp(84.0, 120.0).toDouble();
    final outerR = palette.cardRadius.clamp(10.0, 14.0).toDouble();
    final hasActions = onEdit != null || onUpdate != null || onDelete != null;

    return Pressable(
      onTap: onTap,
      scale: 0.985,
      semanticLabel: label,
      semanticSelected: selected,
      shape: BorderRadius.circular(outerR),
      child: SizedBox(
        width: width,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              height: previewH,
              padding: const EdgeInsets.all(2.5),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(outerR),
                border: Border.all(
                  color: selected ? palette.accent : palette.hairlineStrong,
                  width: selected ? 2.2 : 0.85,
                ),
                boxShadow: selected
                    ? <BoxShadow>[
                        BoxShadow(
                          color: palette.accent.withValues(alpha: 0.22),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ]
                    : null,
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(
                  (outerR - 2.5).clamp(6.0, 12.0),
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    _MiniDesktopPreview(spec: spec),
                    if (badge != null)
                      Positioned(
                        left: 6,
                        top: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5.5,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: badgeIsError
                                ? const Color(0xE6D93025)
                                : const Color(0xB8111622),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            badge!,
                            style: const TextStyle(
                              fontSize: 8.5,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFFFFFFFF),
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ),
                      ),
                    if (selected)
                      Positioned(
                        right: 6,
                        top: 6,
                        child: Container(
                          width: 17,
                          height: 17,
                          decoration: BoxDecoration(
                            color: palette.accent,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: const Color(0xE6FFFFFF),
                              width: 1.3,
                            ),
                            boxShadow: const <BoxShadow>[
                              BoxShadow(
                                color: Color(0x44000000),
                                blurRadius: 4,
                                offset: Offset(0, 1),
                              ),
                            ],
                          ),
                          child: const Center(
                            child: Icon(
                              KitIcons.checkmark,
                              size: 10,
                              color: Color(0xFFFFFFFF),
                            ),
                          ),
                        ),
                      ),
                  ],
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
                    textAlign: hasActions ? TextAlign.left : TextAlign.center,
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
                      padding: const EdgeInsets.only(left: 5),
                      child: Icon(
                        KitIcons.sliderHorizontal3,
                        size: 13.5,
                        color: palette.textSecondary,
                      ),
                    ),
                  ),
                if (onUpdate != null)
                  Pressable(
                    onTap: onUpdate,
                    scale: Pressable.small,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 5),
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
                      padding: const EdgeInsets.only(left: 5),
                      child: confirmingDelete
                          ? Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFF453A),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                zh ? '确认' : 'Del?',
                                style: const TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFFFFFFFF),
                                  decoration: TextDecoration.none,
                                ),
                              ),
                            )
                          : Icon(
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
}

class _MiniDesktopPreview extends StatelessWidget {
  const _MiniDesktopPreview({required this.spec});

  final _MiniDesktopSpec spec;

  @override
  Widget build(BuildContext context) {
    final topPad = spec.barKind == _MiniBarKind.none ? 10.0 : 18.0;
    final botPad = spec.dockKind == _MiniDockKind.none ? 10.0 : 20.0;

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        // Signature wallpaper atmosphere
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: spec.backdrop,
            ),
          ),
        ),
        // Soft ambient wallpaper highlight
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(0.55, -0.35),
              radius: 0.95,
              colors: <Color>[spec.glow, const Color(0x00000000)],
            ),
          ),
        ),
        // Miniature app window(s)
        Padding(
          padding: EdgeInsets.fromLTRB(14, topPad, 14, botPad),
          child: spec.windowKind == _MiniWindowKind.omarchyTiled
              ? _buildTiledWindows()
              : _buildSingleWindow(),
        ),
        // Top bar
        if (spec.barKind != _MiniBarKind.none) _buildTopBar(),
        // Bottom dock / taskbar
        if (spec.dockKind != _MiniDockKind.none) _buildBottomDock(),
      ],
    );
  }

  Widget _buildTiledWindows() => Row(
    children: <Widget>[
      Expanded(
        flex: 5,
        child: Container(
          decoration: BoxDecoration(
            color: const Color(0xE8161A23),
            border: Border.all(color: spec.accent, width: 1.3),
          ),
          padding: const EdgeInsets.all(5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              _line(0.65, const Color(0x88FFFFFF)),
              const SizedBox(height: 3.5),
              _line(0.90, const Color(0x40FFFFFF)),
              const SizedBox(height: 3),
              _line(0.75, const Color(0x30FFFFFF)),
            ],
          ),
        ),
      ),
      const SizedBox(width: 4),
      Expanded(
        flex: 4,
        child: Column(
          children: <Widget>[
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xCC161A23),
                  border: Border.all(color: const Color(0x44FFFFFF), width: 0.7),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xCC161A23),
                  border: Border.all(color: const Color(0x44FFFFFF), width: 0.7),
                ),
              ),
            ),
          ],
        ),
      ),
    ],
  );

  Widget _buildSingleWindow() {
    final isAero = spec.windowKind == _MiniWindowKind.win7Aero;
    final isNiri = spec.windowKind == _MiniWindowKind.niriGradient;
    final isCosmic = spec.windowKind == _MiniWindowKind.cosmicAccent;
    final isBreeze = spec.windowKind == _MiniWindowKind.plasmaBreeze;
    final isTraffic = spec.windowKind == _MiniWindowKind.macTraffic;
    final r = spec.sharp ? 0.0 : (isAero ? 4.5 : (isNiri ? 7.0 : 6.0));
    final bodyBg = spec.darkWindow
        ? const Color(0xDA141821)
        : const Color(0xF2FAFBFE);

    final framed = Container(
      decoration: BoxDecoration(
        color: bodyBg,
        borderRadius: BorderRadius.circular(isNiri ? r - 1.2 : r),
        border: isNiri
            ? null
            : Border.all(
                color: isAero
                    ? const Color(0xDD7AC8FF)
                    : isCosmic
                    ? const Color(0xEE94EBEB)
                    : isBreeze
                    ? const Color(0xCC3DAEE9)
                    : const Color(0x38FFFFFF),
                width: (isAero || isCosmic || isBreeze) ? 1.3 : 0.7,
              ),
        boxShadow: isNiri
            ? null
            : const <BoxShadow>[
                BoxShadow(
                  color: Color(0x52000000),
                  blurRadius: 10,
                  offset: Offset(0, 4),
                ),
              ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(r > 0 ? r - 0.5 : 0),
        child: Column(
          children: <Widget>[
            // Title bar
            Container(
              height: 10.5,
              padding: const EdgeInsets.symmetric(horizontal: 4.5),
              decoration: BoxDecoration(
                gradient: isAero
                    ? const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: <Color>[
                          Color(0xE67BC8FF),
                          Color(0xD62E75B8),
                          Color(0xE01A4B7C),
                        ],
                      )
                    : null,
                color: isAero
                    ? null
                    : (spec.darkWindow
                          ? const Color(0xFF252A36)
                          : const Color(0xFFECEEF3)),
              ),
              child: Row(
                mainAxisAlignment: isTraffic
                    ? MainAxisAlignment.start
                    : MainAxisAlignment.end,
                children: isTraffic
                    ? <Widget>[
                        _dot(3.4, const Color(0xFFFF5F57)),
                        const SizedBox(width: 2.4),
                        _dot(3.4, const Color(0xFFFEBC2E)),
                        const SizedBox(width: 2.4),
                        _dot(3.4, const Color(0xFF28C840)),
                      ]
                    : isAero
                    ? <Widget>[
                        _pill(6, 4.5, const Color(0x70FFFFFF), radius: 1),
                        const SizedBox(width: 1),
                        _pill(6, 4.5, const Color(0x70FFFFFF), radius: 1),
                        const SizedBox(width: 1),
                        _pill(9, 4.5, const Color(0xFFE54538), radius: 1),
                      ]
                    : <Widget>[
                        _dot(3.0, const Color(0x66444A58)),
                        const SizedBox(width: 2.4),
                        _dot(3.0, const Color(0x66444A58)),
                        const SizedBox(width: 2.4),
                        _dot(
                          3.0,
                          spec.windowKind == _MiniWindowKind.win11Fluent
                              ? const Color(0xAA444A58)
                              : const Color(0x88444A58),
                        ),
                      ],
              ),
            ),
            // Realistic miniature sidebar + content skeleton
            Expanded(
              child: Row(
                children: <Widget>[
                  Container(
                    width: 22,
                    color: spec.darkWindow
                        ? const Color(0x14FFFFFF)
                        : const Color(0x0C1A2438),
                    padding: const EdgeInsets.fromLTRB(4, 5, 4, 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        _line(0.85, spec.accent.withValues(alpha: 0.55)),
                        const SizedBox(height: 3.5),
                        _line(0.65, const Color(0x28000000)),
                        const SizedBox(height: 3),
                        _line(0.72, const Color(0x22000000)),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(6, 5, 6, 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          _line(0.55, const Color(0x30000000)),
                          const SizedBox(height: 4),
                          _line(0.92, const Color(0x1A000000)),
                          const SizedBox(height: 3),
                          _line(0.76, const Color(0x16000000)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    if (!isNiri) return framed;
    return Container(
      padding: const EdgeInsets.all(1.5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(r),
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: <Color>[
            Color(0xFFF2F08A),
            Color(0xFF7DECE0),
            Color(0xFF35D8F5),
          ],
        ),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x52000000),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: framed,
    );
  }

  Widget _buildTopBar() {
    if (spec.barKind == _MiniBarKind.pillIslands) {
      return Positioned(
        left: 7,
        right: 7,
        top: 4,
        height: 10,
        child: Row(
          children: <Widget>[
            Container(
              height: 10,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                color: const Color(0xD812161F),
                borderRadius: BorderRadius.circular(5),
                border: Border.all(color: const Color(0x22FFFFFF), width: 0.5),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  _pill(9, 4, spec.accent, radius: 2),
                  const SizedBox(width: 2.5),
                  _dot(3.2, const Color(0x70FFFFFF)),
                  const SizedBox(width: 2),
                  _dot(3.2, const Color(0x55FFFFFF)),
                ],
              ),
            ),
            const Spacer(),
            Container(
              width: 34,
              height: 10,
              decoration: BoxDecoration(
                color: const Color(0xD812161F),
                borderRadius: BorderRadius.circular(5),
                border: Border.all(color: const Color(0x22FFFFFF), width: 0.5),
              ),
              child: Center(
                child: _pill(18, 2.6, const Color(0xCCFFFFFF), radius: 1.5),
              ),
            ),
            const Spacer(),
            Container(
              height: 10,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                color: const Color(0xD812161F),
                borderRadius: BorderRadius.circular(5),
                border: Border.all(color: const Color(0x22FFFFFF), width: 0.5),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  _dot(3.0, const Color(0xFF94E2D5)),
                  const SizedBox(width: 2.5),
                  _dot(3.0, const Color(0xFFF9E2AF)),
                  const SizedBox(width: 2.5),
                  _dot(3.0, const Color(0xCCFFFFFF)),
                ],
              ),
            ),
          ],
        ),
      );
    }
    final isFloating = spec.barKind == _MiniBarKind.floatingCapsule;
    final isMacGlass = spec.barKind == _MiniBarKind.macGlass;
    final isMono = spec.barKind == _MiniBarKind.omarchyMono;

    return Align(
      alignment: Alignment.topCenter,
      child: Container(
        height: isFloating ? 10 : 9.5,
        margin: EdgeInsets.fromLTRB(
          isFloating ? 10 : 0,
          isFloating ? 4 : 0,
          isFloating ? 10 : 0,
          0,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          color: isMacGlass
              ? const Color(0x45FFFFFF)
              : isMono
              ? const Color(0xE60B0E14)
              : const Color(0xB80E121B),
          borderRadius: BorderRadius.circular(
            spec.sharp ? 0 : (isFloating ? 5 : 0),
          ),
          border: isMacGlass
              ? const Border(
                  bottom: BorderSide(color: Color(0x28FFFFFF), width: 0.5),
                )
              : null,
        ),
        child: Stack(
          alignment: Alignment.center,
          children: <Widget>[
            Row(
              children: <Widget>[
                _dot(
                  3,
                  isMacGlass
                      ? const Color(0xD9FFFFFF)
                      : const Color(0xCCFFFFFF),
                ),
                const SizedBox(width: 3),
                _pill(
                  10,
                  2.2,
                  isMono ? spec.accent : const Color(0x70FFFFFF),
                  radius: 1,
                ),
                const Spacer(),
                _dot(2.4, const Color(0x88FFFFFF)),
                const SizedBox(width: 2.5),
                _pill(11, 2.2, const Color(0x99FFFFFF), radius: 1),
              ],
            ),
            if (spec.hasIsland)
              Container(
                width: 22,
                height: 5.5,
                decoration: BoxDecoration(
                  color: const Color(0xFF050608),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(
                    color: const Color(0x24FFFFFF),
                    width: 0.4,
                  ),
                ),
              )
            else if (spec.barKind == _MiniBarKind.darkStrip)
              _pill(14, 2.4, const Color(0x80FFFFFF), radius: 2),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomDock() {
    switch (spec.dockKind) {
      case _MiniDockKind.win11Centered:
        return Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            height: 12,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: const BoxDecoration(
              color: Color(0xD8F2F6FC),
              border: Border(
                top: BorderSide(color: Color(0x66FFFFFF), width: 0.6),
              ),
            ),
            child: Row(
              children: <Widget>[
                _dot(3.5, const Color(0x995B9BF0)),
                const Spacer(),
                _pill(5.5, 5.5, const Color(0xFF0078D4), radius: 1.2),
                const SizedBox(width: 3),
                _pill(14, 5, const Color(0x28000000), radius: 2.5),
                const SizedBox(width: 3),
                _pill(5, 5, const Color(0xFFF5B841), radius: 1.2),
                const SizedBox(width: 2.5),
                _pill(5, 5, const Color(0xFF5C6BC0), radius: 1.2),
                const Spacer(),
                _pill(11, 2.5, const Color(0x70222A38), radius: 1),
              ],
            ),
          ),
        );
      case _MiniDockKind.kdeLeftPanel:
        return Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            height: 11.5,
            padding: const EdgeInsets.symmetric(horizontal: 5),
            decoration: const BoxDecoration(
              color: Color(0xCC1B2432),
              border: Border(
                top: BorderSide(color: Color(0x403DAEE9), width: 0.8),
              ),
            ),
            child: Row(
              children: <Widget>[
                _dot(5, const Color(0xFF3DAEE9)),
                const SizedBox(width: 4),
                _pill(12, 4.5, const Color(0x483DAEE9), radius: 1.5),
                const SizedBox(width: 3),
                _pill(10, 4.5, const Color(0x26FFFFFF), radius: 1.5),
                const Spacer(),
                _dot(2.5, const Color(0x99FFFFFF)),
                const SizedBox(width: 2.5),
                _pill(10, 2.5, const Color(0xBBFFFFFF), radius: 1),
              ],
            ),
          ),
        );
      case _MiniDockKind.win7AeroOrb:
        return Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            height: 13,
            padding: const EdgeInsets.symmetric(horizontal: 5),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[Color(0xD62A5A8C), Color(0xEB0E233A)],
              ),
              border: Border(
                top: BorderSide(color: Color(0x99A6E0FF), width: 0.7),
              ),
            ),
            child: Row(
              children: <Widget>[
                Container(
                  width: 8.5,
                  height: 8.5,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: <Color>[
                        Color(0xFF9DF0FF),
                        Color(0xFF2186D8),
                        Color(0xFF0A325C),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                _pill(16, 6, const Color(0x4580C8FF), radius: 1.5),
                const SizedBox(width: 3),
                _pill(12, 6, const Color(0x28FFFFFF), radius: 1.5),
                const Spacer(),
                _pill(11, 2.6, const Color(0xCCFFFFFF), radius: 1),
              ],
            ),
          ),
        );
      case _MiniDockKind.gnomeDash:
      case _MiniDockKind.cosmicDock:
      case _MiniDockKind.materialPill:
      case _MiniDockKind.macFloating:
        final darkDock =
            spec.dockKind == _MiniDockKind.gnomeDash ||
            spec.dockKind == _MiniDockKind.cosmicDock;
        final dockR = spec.sharp ? 0.0 : 6.0;
        return Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            height: 12,
            margin: const EdgeInsets.only(bottom: 4.5),
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              color: darkDock
                  ? const Color(0xB8141820)
                  : const Color(0x96FFFFFF),
              borderRadius: BorderRadius.circular(dockR),
              border: Border.all(
                color: darkDock
                    ? const Color(0x30FFFFFF)
                    : const Color(0x70FFFFFF),
                width: 0.6,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                _dot(5.2, const Color(0xFF34A853)),
                const SizedBox(width: 3.5),
                _dot(5.2, const Color(0xFF4285F4)),
                const SizedBox(width: 3.5),
                _dot(5.2, const Color(0xFFFBBC05)),
                const SizedBox(width: 3.5),
                _dot(5.2, const Color(0xFFEA4335)),
                const SizedBox(width: 3.5),
                _dot(5.2, const Color(0xFFA855F7)),
              ],
            ),
          ),
        );
      case _MiniDockKind.none:
        return const SizedBox.shrink();
    }
  }

  Widget _dot(double size, Color c) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: c, shape: BoxShape.circle),
  );

  Widget _pill(double w, double h, Color c, {double radius = 2}) => Container(
    width: w,
    height: h,
    decoration: BoxDecoration(
      color: c,
      borderRadius: BorderRadius.circular(radius),
    ),
  );

  Widget _line(double factor, Color c) => FractionallySizedBox(
    widthFactor: factor,
    child: Container(
      height: 2.2,
      decoration: BoxDecoration(
        color: c,
        borderRadius: BorderRadius.circular(99),
      ),
    ),
  );
}
