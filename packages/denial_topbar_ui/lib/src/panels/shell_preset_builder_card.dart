import 'dart:io';

import 'package:denial_design/kit_controls.dart'
    show KitSegmentOption, KitTextField;
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_settings_blueprint.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_store.dart' show kitStore;
import 'package:denial_design/kit_style.dart';
import 'package:denial_module_engine/desktop_pack_loader.dart'
    show
        DesktopPackBundle,
        DesktopPackSlotRecipe,
        composeDesktopPackFromRecipe,
        desktopPackRuntime,
        readDesktopPackSlotRecipe;
import 'package:denial_module_engine/kit_presets.dart' show kitPreset, kitPresets;
import 'package:denial_module_engine/shell_preset.dart';
import 'package:denial_module_engine/shell_preset_catalog.dart'
    show kShellPresetDefaultDock, shellPresetBarWith;
import 'package:denial_module_engine/shell_surface_runtime.dart'
    show shellSurfaceRuntime;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_preferences.dart';
import '../surface/shell_window_frame_sync.dart' show clearStyleTweakMemory;
import '../bar_settings.dart';

/// Full 5-slot orthogonal desktop pack composer & editor with live blueprint
/// preview.
///
/// Authors self-contained directory Desktop Packs (`pack.json`, `look.json`,
/// `window_frame.json`, `manifest.json`) with independent Bar, Dock/Taskbar,
/// Control & Notification Panel, Window Frame, and Visual Look slots so every
/// user-created desktop style runs with 100% parity alongside built-in presets.
class ShellPresetBuilderCard extends ConsumerStatefulWidget {
  const ShellPresetBuilderCard({
    required this.onCancel,
    required this.onSaved,
    this.onPackSaved,
    this.editing,
    this.editingPack,
    super.key,
  });

  final ShellPreset? editing;
  final DesktopPackBundle? editingPack;
  final VoidCallback onCancel;
  final ValueChanged<ShellPreset> onSaved;
  final ValueChanged<DesktopPackBundle>? onPackSaved;

  @override
  ConsumerState<ShellPresetBuilderCard> createState() =>
      _ShellPresetBuilderCardState();
}

class _ShellPresetBuilderCardState
    extends ConsumerState<ShellPresetBuilderCard> {
  final TextEditingController _nameCtrl = TextEditingController();

  // Slot 1: Bar state
  String _barEdge = 'none'; // none | top | bottom | left | right
  String _barShape = 'edge'; // edge | floating | islands
  String _workspaceStyle = 'dots'; // numbers | dots | pills
  final Set<String> _barStart = <String>{};
  final Set<String> _barCenter = <String>{};
  final Set<String> _barEnd = <String>{};

  // Slot 2: Dock / Taskbar state (canonical part IDs)
  String _dockKind = 'none'; // none | dock | taskbar
  String _dockEdge = 'bottom'; // bottom | left | right
  final Set<String> _dockExtras = <String>{};

  // Slot 3: Control & Notification Panels
  String _panelFamily = 'mac';

  // Slot 4: Window Frame
  String _windowFrameId = 'macos';

  // Slot 5: Visual / Look / Geometry
  String _lookId = 'gnome';
  String _cornerStyle = 'rounded'; // rounded | moderate | sharp

  Map<String, Object?> _extraBarDefaults = const <String, Object?>{};
  Map<String, Object?> _extraDockDefaults = const <String, Object?>{};

  @override
  void initState() {
    super.initState();
    final editPack = widget.editingPack;
    final edit = widget.editing;
    if (editPack != null) {
      final recipe = readDesktopPackSlotRecipe(editPack);
      if (recipe != null) {
        _loadFromRecipe(recipe, setName: true);
      } else {
        _loadBlank();
        _nameCtrl.text = editPack.name;
      }
    } else if (edit != null) {
      _loadFromPreset(edit, setName: true);
    } else {
      _loadBlank();
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  void _loadBlank() {
    _barEdge = 'none';
    _barShape = 'edge';
    _workspaceStyle = 'dots';
    _barStart.clear();
    _barCenter.clear();
    _barEnd.clear();
    _dockKind = 'none';
    _dockEdge = 'bottom';
    _dockExtras.clear();
    _panelFamily = 'mac';
    _windowFrameId = 'macos';
    _lookId = 'gnome';
    _cornerStyle = 'rounded';
    _extraBarDefaults = const <String, Object?>{};
    _extraDockDefaults = const <String, Object?>{};
  }

  void _loadGnomeStarter() {
    _loadFromPreset(ShellPreset.gnome, setName: false);
    if (_nameCtrl.text.trim().isEmpty) _nameCtrl.text = 'GNOME';
  }

  void _loadFromCurrent() {
    final activePack = desktopPackRuntime.activePack;
    if (activePack != null) {
      final existingRecipe = readDesktopPackSlotRecipe(activePack);
      if (existingRecipe != null) {
        _loadFromRecipe(existingRecipe, setName: false);
        return;
      }
    }
    final settings = ref.read(barSettingsProvider).value;
    final dockLayout = shellSurfaceRuntime.dockRuntime().layout;
    final cur = ShellPreset.byId(kitPreset.value);
    final snap = ShellPreset(
      id: cur.id,
      label: '',
      group: ShellPresetGroup.user,
      look: kitStyle.chosen,
      barMode: shellSurfaceRuntime.barMode.key,
      dockVisible: kitDockEnabled.value,
      bar: settings?.layoutJson() ?? cur.bar,
      dock: dockLayout != null && dockLayout.isNotEmpty ? dockLayout : cur.dock,
      settingsBlueprint: cur.settingsBlueprint,
    );
    _loadFromPreset(snap, setName: false);
  }

  void _loadFromRecipe(DesktopPackSlotRecipe recipe, {required bool setName}) {
    if (setName) _nameCtrl.text = recipe.name;
    _barEdge = recipe.barEdge;
    _barShape = recipe.barShape == 'strip' ? 'edge' : recipe.barShape;
    _workspaceStyle = recipe.workspaceStyle;
    _barStart
      ..clear()
      ..addAll(recipe.barStart);
    _barCenter
      ..clear()
      ..addAll(recipe.barCenter);
    if (recipe.includeIsland) _barCenter.add('island');
    _barEnd
      ..clear()
      ..addAll(recipe.barEnd);
    _dockKind = recipe.dockKind;
    _dockEdge = recipe.dockEdge;
    _dockExtras
      ..clear()
      ..addAll(recipe.dockLeading)
      ..addAll(recipe.dockTrailing);
    _panelFamily = recipe.panelFamily;
    _windowFrameId = recipe.windowFrameId;
    _lookId = recipe.lookId;
    _cornerStyle = recipe.cornerStyle;
    _extraBarDefaults = recipe.extraBarDefaults;
    _extraDockDefaults = recipe.extraDockDefaults;
  }

  void _loadFromPreset(ShellPreset preset, {required bool setName}) {
    final recipe = DesktopPackSlotRecipe.fromBuiltinPreset(preset);
    _loadFromRecipe(recipe, setName: setName);
  }

  void _setBarEdge(String edge) {
    setState(() {
      _barEdge = edge;
      // Avoid edge collision between bar and dock/taskbar.
      if (_dockKind != 'none' && _dockEdge == edge) {
        _dockEdge = edge == 'bottom' ? 'left' : 'bottom';
      }
      if (edge != 'none' &&
          _barStart.isEmpty &&
          _barCenter.isEmpty &&
          _barEnd.isEmpty) {
        _barStart.add('workspaces');
        _barEnd.addAll(<String>['status', 'clock']);
      }
    });
  }

  void _setDockKind(String kind) {
    setState(() {
      _dockKind = kind;
      if (kind != 'none' && _barEdge == _dockEdge) {
        _dockEdge = _barEdge == 'bottom' ? 'left' : 'bottom';
      }
      _dockExtras.clear();
      if (kind == 'taskbar') {
        _dockExtras.addAll(const <String>[
          'taskbar.widgets_button',
          'dock.launcher',
          'taskbar.search_pill',
          'taskbar.task_view',
          'status.tray',
          'taskbar.quick_pill',
          'taskbar.clock_stacked',
          'taskbar.show_desktop',
        ]);
      } else if (kind == 'dock') {
        _dockExtras.addAll(const <String>[
          'dock.launcher',
          'dock.stacks',
          'dock.trash',
        ]);
      }
    });
  }

  void _toggleSet(Set<String> target, String item) {
    setState(() {
      if (!target.remove(item)) target.add(item);
    });
  }

  static const Set<String> _kLeadingPartIds = <String>{
    'taskbar.widgets_button',
    'dock.flex',
    'dock.launcher',
    'taskbar.search_pill',
    'taskbar.task_view',
  };

  List<String> _resolveDockLeading() {
    if (_dockKind == 'taskbar') {
      final out = <String>[
        if (_dockExtras.contains('taskbar.widgets_button'))
          'taskbar.widgets_button',
        if (_dockExtras.contains('taskbar.widgets_button')) 'dock.flex',
        if (_dockExtras.contains('dock.launcher')) 'dock.launcher',
        if (_dockExtras.contains('taskbar.search_pill')) 'taskbar.search_pill',
        if (_dockExtras.contains('taskbar.task_view')) 'taskbar.task_view',
      ];
      return out;
    }
    return <String>[
      for (final id in _dockExtras)
        if (_kLeadingPartIds.contains(id)) id,
    ];
  }

  List<String> _resolveDockTrailing() {
    if (_dockKind == 'taskbar') {
      return <String>[
        if (_dockExtras.contains('status.tray')) 'status.tray',
        if (_dockExtras.contains('taskbar.ime')) 'taskbar.ime',
        if (_dockExtras.contains('taskbar.quick_pill')) 'taskbar.quick_pill',
        if (_dockExtras.contains('taskbar.clock_stacked'))
          'taskbar.clock_stacked',
        if (_dockExtras.contains('taskbar.show_desktop'))
          'taskbar.show_desktop',
      ];
    }
    return <String>[
      if (_dockExtras.contains('dock.stacks')) 'dock.stacks',
      if (_dockExtras.contains('dock.trash')) 'dock.trash',
    ];
  }

  DesktopPackSlotRecipe _buildDraftRecipe(bool zh) {
    final rawName = _nameCtrl.text.trim();
    final packNum = desktopPackRuntime.fullPacks.length + 1;
    final label = rawName.isEmpty
        ? (zh ? '自定义桌面 $packNum' : 'Custom Desktop $packNum')
        : rawName;
    final showBar = _barEdge != 'none';
    final hasIsland = showBar && _barCenter.contains('island');
    return DesktopPackSlotRecipe(
      id: widget.editingPack?.id,
      name: label,
      zhName: label,
      barEdge: _barEdge,
      barShape: _barShape == 'edge' ? 'strip' : _barShape,
      includeIsland: hasIsland,
      workspaceStyle: _workspaceStyle,
      barStart: _barStart.toList(growable: false),
      barCenter: _barCenter.toList(growable: false),
      barEnd: _barEnd.toList(growable: false),
      dockKind: _dockKind,
      dockEdge: _dockEdge,
      dockLeading: _resolveDockLeading(),
      dockTrailing: _resolveDockTrailing(),
      panelFamily: _panelFamily,
      windowFrameId: _windowFrameId,
      lookId: _lookId,
      cornerStyle: _cornerStyle,
      extraBarDefaults: _extraBarDefaults,
      extraDockDefaults: _extraDockDefaults,
    );
  }

  ShellPreset _buildLegacyPreset(bool zh) {
    final existing = widget.editing!;
    final recipe = _buildDraftRecipe(zh);
    final showBar = recipe.barEdge != 'none';
    final dockVisible = recipe.dockKind != 'none';
    final isTaskbar = recipe.dockKind == 'taskbar';
    final barJson = shellPresetBarWith(<String, Object?>{
      ..._extraBarDefaults,
      if (showBar) 'barSide': recipe.barEdge,
      'shape': recipe.barShape,
      'workspaceStyle': recipe.workspaceStyle,
      'start': recipe.barStart,
      'center': recipe.barCenter,
      'end': recipe.barEnd,
      if (recipe.cornerStyle == 'sharp')
        'cornerRadius': 0.0
      else if (recipe.cornerStyle == 'moderate')
        'cornerRadius': 6.0,
    });
    final dockJson = <String, Object?>{
      ...(isTaskbar ? ShellPreset.taskbar.dock : kShellPresetDefaultDock),
      'position': recipe.dockEdge,
      'shape': isTaskbar ? 'bar' : 'floating',
      'leading': recipe.dockLeading,
      'trailing': recipe.dockTrailing,
    };
    final bp = ShellSettingsBlueprint(
      hubOverrides: <String, ShellSettingsHubOverride>{
        if (!recipe.includeIsland)
          'bar': const ShellSettingsHubOverride(
            hiddenTabs: <String>['island'],
          ),
        if (!dockVisible)
          'dock': const ShellSettingsHubOverride(hidden: true),
      },
    );
    return ShellPreset(
      id: existing.id,
      label: recipe.name,
      group: ShellPresetGroup.user,
      look: recipe.lookId,
      barMode: showBar ? 'shown' : 'hidden',
      dockVisible: dockVisible,
      bar: barJson,
      dock: dockJson,
      settingsBlueprint: bp,
    );
  }

  void _save(bool zh) {
    // Editing a legacy ShellPreset keeps updating it in-place.
    if (widget.editing != null && widget.editingPack == null) {
      final built = _buildLegacyPreset(zh);
      kitPresets.save(built, keepMemory: false);
      applyShellPreset(ref, built, fresh: true);
      widget.onSaved(built);
      return;
    }

    // Creating a new desktop style or editing an existing directory pack writes
    // a complete, self-contained 4-file Desktop Pack (`pack.json`, `look.json`,
    // `window_frame.json`, `manifest.json`) with zero fallback to `'mac'`.
    final rootDir =
        desktopPackRuntime.rootDirectory ??
        kitStore.file?.parent ??
        Directory.systemTemp;
    final recipe = _buildDraftRecipe(zh);
    final pack = composeDesktopPackFromRecipe(
      rootDirectory: rootDir,
      recipe: recipe,
      overwriteExisting: widget.editingPack != null,
    );
    clearStyleTweakMemory(pack.id);
    desktopPackRuntime.scanAndRegister(rootDir, restoreActive: false);
    final registered = desktopPackRuntime.byId(pack.id) ?? pack;
    desktopPackRuntime.activate(registered, persist: true);
    widget.onPackSaved?.call(registered);
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final p = KitSettingsThemePalette.of(context);
    final isEdit = widget.editing != null || widget.editingPack != null;

    return KitSettingsSection(
      title: isEdit
          ? (zh ? '编辑桌面风格' : 'Edit Desktop Style')
          : (zh ? '从零装配桌面风格（5 槽位正交组合）' : 'Compose Desktop Style (5 Orthogonal Slots)'),
      children: <Widget>[
        // Live desktop blueprint preview
        Padding(
          padding: EdgeInsets.fromLTRB(p.cardPadding, 12, p.cardPadding, 8),
          child: _LivePresetBlueprintPreview(
            barEdge: _barEdge,
            barShape: _barShape,
            barStart: _barStart,
            barCenter: _barCenter,
            barEnd: _barEnd,
            dockKind: _dockKind,
            dockEdge: _dockEdge,
            lookId: _lookId,
            sharp: _cornerStyle == 'sharp',
            palette: p,
          ),
        ),
        // Starter quick-fills
        Padding(
          padding: EdgeInsets.fromLTRB(p.cardPadding, 4, p.cardPadding, 10),
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              KitSettingsChip(
                label: zh ? '空白画布' : 'Blank',
                selected: _barEdge == 'none' && _dockKind == 'none',
                onTap: () => setState(_loadBlank),
              ),
              KitSettingsChip(
                label: zh ? '载入当前' : 'Current',
                selected: false,
                onTap: () => setState(_loadFromCurrent),
              ),
              KitSettingsChip(
                label: 'GNOME',
                selected: false,
                onTap: () => setState(_loadGnomeStarter),
              ),
              KitSettingsChip(
                label: 'macOS',
                selected: false,
                onTap: () => setState(() => _loadFromPreset(ShellPreset.mac, setName: false)),
              ),
              KitSettingsChip(
                label: 'Windows 11',
                selected: false,
                onTap: () => setState(() => _loadFromPreset(ShellPreset.taskbar, setName: false)),
              ),
              KitSettingsChip(
                label: 'Omarchy',
                selected: false,
                onTap: () => setState(() => _loadFromPreset(ShellPreset.omarchy, setName: false)),
              ),
            ],
          ),
        ),
        KitSettingsRow(
          label: zh ? '名称' : 'Name',
          trailing: SizedBox(
            width: 220,
            child: KitTextField(
              controller: _nameCtrl,
              height: 30,
              hintText: zh ? '例如：GNOME / 极简桌面' : 'e.g. GNOME / Minimal',
              onSubmitted: (_) => _save(zh),
            ),
          ),
        ),
        KitSettingsSegmentedRow<String>(
          label: zh ? '主栏位置' : 'Bar Position',
          value: _barEdge,
          options: <KitSegmentOption<String>>[
            KitSegmentOption<String>(value: 'none', label: zh ? '无' : 'None'),
            KitSegmentOption<String>(value: 'top', label: zh ? '顶部' : 'Top'),
            KitSegmentOption<String>(value: 'bottom', label: zh ? '底部' : 'Bottom'),
            KitSegmentOption<String>(value: 'left', label: zh ? '左侧' : 'Left'),
            KitSegmentOption<String>(value: 'right', label: zh ? '右侧' : 'Right'),
          ],
          onChanged: _setBarEdge,
        ),
        if (_barEdge != 'none') ...<Widget>[
          KitSettingsSegmentedRow<String>(
            label: zh ? '主栏形态' : 'Bar Shape',
            value: _barShape,
            options: <KitSegmentOption<String>>[
              KitSegmentOption<String>(value: 'edge', label: zh ? '贴边' : 'Edge'),
              KitSegmentOption<String>(value: 'floating', label: zh ? '悬浮' : 'Floating'),
              KitSegmentOption<String>(value: 'islands', label: zh ? '分段岛' : 'Islands'),
            ],
            onChanged: (v) => setState(() => _barShape = v),
          ),
          _buildZoneRow(
            zh ? '左侧区模块' : 'Start Zone',
            _barStart,
            <({String id, String label})>[
              (id: 'system', label: zh ? '系统菜单' : 'Menu'),
              (id: 'workspaces', label: zh ? '工作区' : 'Workspaces'),
              (id: 'app', label: zh ? '当前应用' : 'Active App'),
            ],
          ),
          _buildZoneRow(
            zh ? '居中区模块' : 'Center Zone',
            _barCenter,
            <({String id, String label})>[
              (id: 'island', label: zh ? '灵动岛' : 'Island'),
              (id: 'clock', label: zh ? '时钟' : 'Clock'),
              (id: 'workspaces', label: zh ? '工作区' : 'Workspaces'),
            ],
          ),
          _buildZoneRow(
            zh ? '右侧区模块' : 'End Zone',
            _barEnd,
            <({String id, String label})>[
              (id: 'status', label: zh ? '状态项' : 'Status'),
              (id: 'tray', label: zh ? '托盘' : 'Tray'),
              (id: 'clock', label: zh ? '时钟' : 'Clock'),
            ],
          ),
          KitSettingsSegmentedRow<String>(
            label: zh ? '工作区样式' : 'Workspace Indicator',
            value: _workspaceStyle,
            options: <KitSegmentOption<String>>[
              KitSegmentOption<String>(value: 'numbers', label: zh ? '数字' : 'Numbers'),
              KitSegmentOption<String>(value: 'dots', label: zh ? '圆点' : 'Dots'),
              KitSegmentOption<String>(value: 'pills', label: zh ? '胶囊' : 'Pills'),
            ],
            onChanged: (v) => setState(() => _workspaceStyle = v),
          ),
        ],
        KitSettingsSegmentedRow<String>(
          label: zh ? '程序坞 / 任务栏' : 'Dock / Taskbar',
          value: _dockKind,
          options: <KitSegmentOption<String>>[
            KitSegmentOption<String>(value: 'none', label: zh ? '无' : 'None'),
            KitSegmentOption<String>(value: 'dock', label: zh ? '悬浮程序坞' : 'Dock'),
            KitSegmentOption<String>(value: 'taskbar', label: zh ? '贴边任务栏' : 'Taskbar'),
          ],
          onChanged: _setDockKind,
        ),
        if (_dockKind != 'none') ...<Widget>[
          KitSettingsSegmentedRow<String>(
            label: zh ? '停靠边缘' : 'Dock Edge',
            value: _dockEdge,
            options: <KitSegmentOption<String>>[
              if (_barEdge != 'bottom')
                KitSegmentOption<String>(value: 'bottom', label: zh ? '底部' : 'Bottom'),
              if (_barEdge != 'left')
                KitSegmentOption<String>(value: 'left', label: zh ? '左侧' : 'Left'),
              if (_barEdge != 'right')
                KitSegmentOption<String>(value: 'right', label: zh ? '右侧' : 'Right'),
            ],
            onChanged: (v) => setState(() => _dockEdge = v),
          ),
          _buildZoneRow(
            zh ? '底栏规范部件' : 'Dock / Taskbar Parts',
            _dockExtras,
            _dockKind == 'taskbar'
                ? <({String id, String label})>[
                    (id: 'taskbar.widgets_button', label: zh ? '天气' : 'Widgets'),
                    (id: 'dock.launcher', label: zh ? '开始' : 'Start'),
                    (id: 'taskbar.search_pill', label: zh ? '搜索' : 'Search'),
                    (id: 'taskbar.task_view', label: zh ? '任务视图' : 'Task View'),
                    (id: 'status.tray', label: zh ? '托盘' : 'Tray'),
                    (id: 'taskbar.quick_pill', label: zh ? '快捷设置' : 'Quick'),
                    (id: 'taskbar.clock_stacked', label: zh ? '时钟' : 'Clock'),
                    (id: 'taskbar.show_desktop', label: zh ? '显示桌面' : 'Peek'),
                  ]
                : <({String id, String label})>[
                    (id: 'dock.launcher', label: zh ? '启动器' : 'Launcher'),
                    (id: 'dock.stacks', label: zh ? '堆栈' : 'Stacks'),
                    (id: 'dock.trash', label: zh ? '废纸篓' : 'Trash'),
                  ],
          ),
        ],
        KitSettingsSegmentedRow<String>(
          label: zh ? '控制与通知面板槽位' : 'Control & Notification Panels',
          value: _panelFamily,
          options: <KitSegmentOption<String>>[
            const KitSegmentOption<String>(value: 'mac', label: 'macOS'),
            const KitSegmentOption<String>(value: 'taskbar', label: 'Fluent'),
            const KitSegmentOption<String>(value: 'gnome', label: 'GNOME'),
            const KitSegmentOption<String>(value: 'plasma', label: 'Plasma'),
            const KitSegmentOption<String>(value: 'omarchy', label: 'Omarchy'),
            KitSegmentOption<String>(
              value: 'capsule',
              label: zh ? '抽屉' : 'Drawer',
            ),
            const KitSegmentOption<String>(value: 'material', label: 'Dux'),
          ],
          onChanged: (v) => setState(() => _panelFamily = v),
        ),
        KitSettingsSegmentedRow<String>(
          label: zh ? '窗框样式槽位' : 'Window Frame Slot',
          value: _windowFrameId,
          options: <KitSegmentOption<String>>[
            KitSegmentOption<String>(
              value: 'macos',
              label: zh ? '交通灯' : 'macOS',
            ),
            const KitSegmentOption<String>(value: 'windows', label: 'Win11'),
            const KitSegmentOption<String>(value: 'aero', label: 'Win7 Aero'),
            const KitSegmentOption<String>(value: 'niri', label: 'Niri'),
            const KitSegmentOption<String>(value: 'breeze', label: 'Breeze'),
            const KitSegmentOption<String>(value: 'adwaita', label: 'Adwaita'),
            const KitSegmentOption<String>(value: 'cosmic', label: 'COSMIC'),
            const KitSegmentOption<String>(value: 'omarchy', label: 'Omarchy'),
          ],
          onChanged: (v) => setState(() => _windowFrameId = v),
        ),
        KitSettingsSegmentedRow<String>(
          label: zh ? '视觉外观（Look）' : 'Visual Look',
          value: _lookId,
          options: const <KitSegmentOption<String>>[
            KitSegmentOption<String>(value: 'mac', label: 'macOS'),
            KitSegmentOption<String>(value: 'windows', label: 'Windows'),
            KitSegmentOption<String>(value: 'gnome', label: 'GNOME'),
            KitSegmentOption<String>(value: 'plasma', label: 'Plasma'),
            KitSegmentOption<String>(value: 'cosmic', label: 'COSMIC'),
            KitSegmentOption<String>(value: 'dms', label: 'Material'),
            KitSegmentOption<String>(value: 'noctalia', label: 'Noctalia'),
            KitSegmentOption<String>(value: 'niri', label: 'Niri'),
            KitSegmentOption<String>(value: 'omarchy', label: 'Omarchy'),
          ],
          onChanged: (v) => setState(() => _lookId = v),
        ),
        KitSettingsSegmentedRow<String>(
          label: zh ? '圆角几何' : 'Corner Geometry',
          value: _cornerStyle,
          options: <KitSegmentOption<String>>[
            KitSegmentOption<String>(value: 'rounded', label: zh ? '圆润' : 'Rounded'),
            KitSegmentOption<String>(value: 'moderate', label: zh ? '适中' : 'Moderate'),
            KitSegmentOption<String>(value: 'sharp', label: zh ? '直角' : 'Sharp'),
          ],
          onChanged: (v) => setState(() => _cornerStyle = v),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(p.cardPadding + 2, 10, p.cardPadding + 2, 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: <Widget>[
              KitSettingsButton(
                label: zh ? '取消' : 'Cancel',
                onTap: widget.onCancel,
              ),
              const SizedBox(width: 8),
              KitSettingsButton(
                label: isEdit
                    ? (zh ? '保存并应用' : 'Save & Apply')
                    : (zh ? '创建并应用' : 'Create & Apply'),
                primary: true,
                onTap: () => _save(zh),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildZoneRow(
    String label,
    Set<String> selected,
    List<({String id, String label})> items,
  ) {
    return KitSettingsRow(
      label: label,
      trailing: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: <Widget>[
          for (final item in items)
            KitSettingsChip(
              label: item.label,
              selected: selected.contains(item.id),
              onTap: () => _toggleSet(selected, item.id),
            ),
        ],
      ),
    );
  }
}

class _LivePresetBlueprintPreview extends StatelessWidget {
  const _LivePresetBlueprintPreview({
    required this.barEdge,
    required this.barShape,
    required this.barStart,
    required this.barCenter,
    required this.barEnd,
    required this.dockKind,
    required this.dockEdge,
    required this.lookId,
    required this.sharp,
    required this.palette,
  });

  final String barEdge;
  final String barShape;
  final Set<String> barStart;
  final Set<String> barCenter;
  final Set<String> barEnd;
  final String dockKind;
  final String dockEdge;
  final String lookId;
  final bool sharp;
  final KitSettingsThemePalette palette;

  List<Color> _wallpaperColors() => switch (lookId) {
    'mac' => const <Color>[Color(0xFF1D2B4B), Color(0xFF3E356B)],
    'windows' => const <Color>[Color(0xFF193C66), Color(0xFF2869A8)],
    'gnome' => const <Color>[Color(0xFF224C70), Color(0xFF3D7A99)],
    'omarchy' => const <Color>[Color(0xFF16181D), Color(0xFF242933)],
    'noctalia' => const <Color>[Color(0xFF1F223A), Color(0xFF393666)],
    _ => const <Color>[Color(0xFF243347), Color(0xFF475773)],
  };

  @override
  Widget build(BuildContext context) {
    final frameSpec = KitStyle.byId(lookId).windowFrame;
    final trafficLights =
        frameSpec.buttonStyle == KitWindowButtonStyle.trafficLights;
    final isVertBar = barEdge == 'left' || barEdge == 'right';
    final isVertDock = dockEdge == 'left' || dockEdge == 'right';
    final hasIsland = barCenter.contains('island');
    final barR = sharp ? 0.0 : (barShape == 'edge' ? 0.0 : 5.0);

    Widget buildBar() {
      final margin = barShape == 'edge' ? EdgeInsets.zero : const EdgeInsets.all(5);
      return Container(
        margin: margin,
        width: isVertBar ? 14 : null,
        height: isVertBar ? null : 14,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          color: const Color(0xCC181B22),
          borderRadius: BorderRadius.circular(barR),
        ),
        child: isVertBar
            ? null
            : Row(
                children: <Widget>[
                  if (barStart.isNotEmpty)
                    Container(
                      width: 24,
                      height: 4,
                      decoration: BoxDecoration(
                        color: const Color(0xCCFFFFFF),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  const Spacer(),
                  if (hasIsland)
                    Container(
                      width: 30,
                      height: 7,
                      decoration: BoxDecoration(
                        color: const Color(0xFF000000),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    )
                  else if (barCenter.isNotEmpty)
                    Container(
                      width: 22,
                      height: 4,
                      decoration: BoxDecoration(
                        color: const Color(0xCCFFFFFF),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  const Spacer(),
                  if (barEnd.isNotEmpty)
                    Container(
                      width: 26,
                      height: 4,
                      decoration: BoxDecoration(
                        color: const Color(0xCCFFFFFF),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                ],
              ),
      );
    }

    Widget buildDock() {
      final isTaskbar = dockKind == 'taskbar';
      return Align(
        alignment: switch (dockEdge) {
          'left' => Alignment.centerLeft,
          'right' => Alignment.centerRight,
          _ => Alignment.bottomCenter,
        },
        child: Container(
          margin: isTaskbar ? EdgeInsets.zero : const EdgeInsets.all(6),
          width: isVertDock ? (isTaskbar ? 18 : 14) : (isTaskbar ? double.infinity : 92),
          height: isVertDock ? (isTaskbar ? double.infinity : 66) : (isTaskbar ? 16 : 14),
          decoration: BoxDecoration(
            color: const Color(0xCCFFFFFF),
            borderRadius: BorderRadius.circular(
              sharp || isTaskbar ? 0 : 7,
            ),
          ),
        ),
      );
    }

    final windowCard = Center(
      child: Container(
        width: 148,
        height: 68,
        decoration: BoxDecoration(
          color: palette.cardBg.withValues(alpha: 0.94),
          borderRadius: BorderRadius.circular(sharp ? 0 : 7),
          border: Border.all(
            color: frameSpec.hasAccentBorder
                ? palette.accent
                : const Color(0x33FFFFFF),
            width: frameSpec.hasAccentBorder ? 1.4 : 0.8,
          ),
        ),
        child: Align(
          alignment: Alignment.topCenter,
          child: Container(
            height: 14,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              color: palette.textPrimary.withValues(alpha: 0.06),
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(sharp ? 0 : 6),
              ),
            ),
            child: Row(
              mainAxisAlignment:
                  frameSpec.buttonSide == KitWindowCaptionSide.left
                  ? MainAxisAlignment.start
                  : MainAxisAlignment.end,
              children: <Widget>[
                _dot(trafficLights
                    ? const Color(0xFFFF5F57)
                    : palette.textTertiary),
                const SizedBox(width: 4),
                _dot(trafficLights
                    ? const Color(0xFFFEBC2E)
                    : palette.textTertiary),
                const SizedBox(width: 4),
                _dot(trafficLights
                    ? const Color(0xFF28C840)
                    : palette.textTertiary),
              ],
            ),
          ),
        ),
      ),
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(sharp ? 0 : 10),
      child: Container(
        height: 132,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: _wallpaperColors(),
          ),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            windowCard,
            if (barEdge == 'top')
              Align(alignment: Alignment.topCenter, child: buildBar()),
            if (barEdge == 'bottom')
              Align(alignment: Alignment.bottomCenter, child: buildBar()),
            if (barEdge == 'left')
              Align(alignment: Alignment.centerLeft, child: buildBar()),
            if (barEdge == 'right')
              Align(alignment: Alignment.centerRight, child: buildBar()),
            if (dockKind != 'none') buildDock(),
          ],
        ),
      ),
    );
  }

  Widget _dot(Color c) => Container(
    width: 5,
    height: 5,
    decoration: BoxDecoration(color: c, shape: BoxShape.circle),
  );
}
