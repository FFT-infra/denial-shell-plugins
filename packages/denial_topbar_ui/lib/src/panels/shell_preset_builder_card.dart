import 'package:denial_design/kit_controls.dart'
    show KitSegmentOption, KitTextField;
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_settings_blueprint.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_window_frame_spec.dart';
import 'package:denial_module_engine/kit_presets.dart' show kitPreset, kitPresets;
import 'package:denial_module_engine/shell_preset.dart';
import 'package:denial_module_engine/shell_preset_catalog.dart'
    show kShellPresetDefaultDock, shellPresetBarWith;
import 'package:denial_module_engine/shell_surface_runtime.dart'
    show shellSurfaceRuntime;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_preferences.dart';
import '../bar_settings.dart';

/// Full from-scratch desktop preset builder & editor with live desktop preview.
///
/// Users can start from a genuinely empty canvas (every bar, zone, dock/taskbar,
/// workspace style, corner radius, and window look configurable) or prefill from
/// GNOME / macOS / Windows / Dux / Omarchy / Current state, then save or update
/// a first-class user [ShellPreset].
class ShellPresetBuilderCard extends ConsumerStatefulWidget {
  const ShellPresetBuilderCard({
    required this.onCancel,
    required this.onSaved,
    this.editing,
    super.key,
  });

  final ShellPreset? editing;
  final VoidCallback onCancel;
  final ValueChanged<ShellPreset> onSaved;

  @override
  ConsumerState<ShellPresetBuilderCard> createState() =>
      _ShellPresetBuilderCardState();
}

class _ShellPresetBuilderCardState
    extends ConsumerState<ShellPresetBuilderCard> {
  final TextEditingController _nameCtrl = TextEditingController();

  // Bar state
  String _barEdge = 'none'; // none | top | bottom | left | right
  String _barShape = 'edge'; // edge | floating | islands
  String _workspaceStyle = 'dots'; // numbers | dots | pills
  final Set<String> _barStart = <String>{};
  final Set<String> _barCenter = <String>{};
  final Set<String> _barEnd = <String>{};

  // Dock / Taskbar state
  String _dockKind = 'none'; // none | dock | taskbar
  String _dockEdge = 'bottom'; // bottom | left | right
  final Set<String> _dockExtras = <String>{};

  // Visual / Look / Geometry
  String _lookId = 'gnome';
  String _cornerStyle = 'rounded'; // rounded | moderate | sharp

  @override
  void initState() {
    super.initState();
    final edit = widget.editing;
    if (edit != null) {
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
    _lookId = 'gnome';
    _cornerStyle = 'rounded';
  }

  void _loadGnomeStarter() {
    _barEdge = 'top';
    _barShape = 'edge';
    _workspaceStyle = 'pills';
    _barStart
      ..clear()
      ..addAll(<String>['workspaces']);
    _barCenter
      ..clear()
      ..addAll(<String>['clock']);
    _barEnd
      ..clear()
      ..addAll(<String>['status', 'tray']);
    _dockKind = 'dock';
    _dockEdge = 'bottom';
    _dockExtras
      ..clear()
      ..add('launcher');
    _lookId = 'gnome';
    _cornerStyle = 'rounded';
    if (_nameCtrl.text.trim().isEmpty) _nameCtrl.text = 'GNOME';
  }

  void _loadFromCurrent() {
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

  void _loadFromPreset(ShellPreset preset, {required bool setName}) {
    if (setName) _nameCtrl.text = preset.label;
    _lookId = preset.look;
    if (preset.barMode == 'hidden') {
      _barEdge = 'none';
    } else {
      final pos = preset.bar['position']?.toString();
      _barEdge = switch (pos) {
        'bottom' || 'left' || 'right' => pos!,
        _ => 'top',
      };
    }
    final shape = preset.bar['shape']?.toString();
    _barShape = switch (shape) {
      'floating' || 'islands' => shape!,
      _ => 'edge',
    };
    final ws = preset.bar['workspaceStyle']?.toString();
    _workspaceStyle = switch (ws) {
      'numbers' || 'dots' || 'pills' => ws!,
      _ => 'dots',
    };
    _barStart
      ..clear()
      ..addAll(_stringList(preset.bar['start']));
    _barCenter
      ..clear()
      ..addAll(_stringList(preset.bar['center']));
    _barEnd
      ..clear()
      ..addAll(_stringList(preset.bar['end']));

    final dockVisible = preset.dockVisible ?? true;
    if (!dockVisible) {
      _dockKind = 'none';
    } else {
      _dockKind = preset.dock['shape'] == 'bar' ? 'taskbar' : 'dock';
    }
    final dPos = preset.dock['position']?.toString();
    _dockEdge = switch (dPos) {
      'left' || 'right' => dPos!,
      _ => 'bottom',
    };
    _dockExtras.clear();
    for (final s in <String>[
      ..._stringList(preset.dock['leading']),
      ..._stringList(preset.dock['trailing']),
    ]) {
      if (s == 'launcher' || s == 'search' || s == 'clock' || s == 'status') {
        _dockExtras.add(s);
      }
    }
    final cr = (preset.bar['cornerRadius'] as num?)?.toDouble();
    _cornerStyle = cr == 0
        ? 'sharp'
        : (preset.look == 'windows' ? 'moderate' : 'rounded');
  }

  static Iterable<String> _stringList(Object? raw) =>
      raw is List ? raw.map((e) => e.toString()) : const <String>[];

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
      if (kind == 'taskbar' && _dockExtras.isEmpty) {
        _dockExtras.addAll(<String>['launcher', 'search', 'status', 'clock']);
      }
    });
  }

  void _toggleSet(Set<String> target, String item) {
    setState(() {
      if (!target.remove(item)) target.add(item);
    });
  }

  ShellPreset _buildDraftPreset(bool zh) {
    final existing = widget.editing;
    final rawName = _nameCtrl.text.trim();
    final label = rawName.isEmpty
        ? (zh
              ? '自定义预设 ${kitPresets.value.length + 1}'
              : 'Custom Preset ${kitPresets.value.length + 1}')
        : rawName;
    final showBar = _barEdge != 'none';
    final hasIsland = showBar && _barCenter.contains('island');
    final dockVisible = _dockKind != 'none';
    final isTaskbar = _dockKind == 'taskbar';

    final barJson = shellPresetBarWith(<String, Object?>{
      if (showBar) 'position': _barEdge,
      'shape': _barShape,
      'workspaceStyle': _workspaceStyle,
      'start': _barStart.toList(growable: false),
      'center': _barCenter.toList(growable: false),
      'end': _barEnd.toList(growable: false),
      if (_cornerStyle == 'sharp')
        'cornerRadius': 0.0
      else if (_cornerStyle == 'moderate')
        'cornerRadius': 6.0,
    });

    final Map<String, Object?> dockJson;
    if (isTaskbar) {
      dockJson = <String, Object?>{
        ...ShellPreset.taskbar.dock,
        'position': _dockEdge,
        'shape': 'bar',
        'leading': <String>[
          if (_dockExtras.contains('launcher')) 'launcher',
          if (_dockExtras.contains('search')) 'search',
        ],
        'trailing': <String>[
          if (_dockExtras.contains('status')) 'status',
          if (_dockExtras.contains('clock')) 'clock',
        ],
      };
    } else {
      dockJson = <String, Object?>{
        ...kShellPresetDefaultDock,
        'position': _dockEdge,
        'shape': 'floating',
        'leading': <String>[
          if (_dockExtras.contains('launcher')) 'launcher',
          if (_dockExtras.contains('search')) 'search',
        ],
        'trailing': <String>[
          if (_dockExtras.contains('status')) 'status',
          if (_dockExtras.contains('clock')) 'clock',
        ],
      };
    }

    final bp = ShellSettingsBlueprint(
      hubOverrides: <String, ShellSettingsHubOverride>{
        if (!hasIsland)
          'bar': const ShellSettingsHubOverride(
            hiddenTabs: <String>['island'],
          ),
        if (!dockVisible)
          'dock': const ShellSettingsHubOverride(hidden: true),
      },
    );

    return ShellPreset(
      id: existing?.id ?? kitPresets.freshId(),
      label: label,
      group: ShellPresetGroup.user,
      look: _lookId,
      barMode: showBar ? 'shown' : 'hidden',
      dockVisible: dockVisible,
      bar: barJson,
      dock: dockJson,
      settingsBlueprint: bp,
    );
  }

  void _save(bool zh) {
    final built = _buildDraftPreset(zh);
    kitPresets.save(built, keepMemory: false);
    applyShellPreset(ref, built, fresh: true);
    widget.onSaved(built);
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final p = KitSettingsThemePalette.of(context);
    final isEdit = widget.editing != null;

    return KitSettingsSection(
      title: isEdit
          ? (zh ? '编辑预设' : 'Edit Preset')
          : (zh ? '从零构建预设' : 'Build Preset From Scratch'),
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
            zh ? '附加模块' : 'Dock Extras',
            _dockExtras,
            <({String id, String label})>[
              (id: 'launcher', label: zh ? '启动器' : 'Launcher'),
              (id: 'search', label: zh ? '搜索' : 'Search'),
              (id: 'status', label: zh ? '控制中心' : 'Status'),
              (id: 'clock', label: zh ? '时钟' : 'Clock'),
            ],
          ),
        ],
        KitSettingsSegmentedRow<String>(
          label: zh ? '外观与窗口体系' : 'Look & Window Frame',
          value: _lookId,
          options: const <KitSegmentOption<String>>[
            KitSegmentOption<String>(value: 'gnome', label: 'GNOME'),
            KitSegmentOption<String>(value: 'mac', label: 'macOS'),
            KitSegmentOption<String>(value: 'material', label: 'Dux'),
            KitSegmentOption<String>(value: 'windows', label: 'Windows'),
            KitSegmentOption<String>(value: 'noctalia', label: 'Noctalia'),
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
    final frameStyle = resolveKitWindowFrameStyle(KitStyle.byId(lookId).archetype);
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
            color: frameStyle == KitWindowFrameStyle.omarchy
                ? palette.accent
                : const Color(0x33FFFFFF),
            width: frameStyle == KitWindowFrameStyle.omarchy ? 1.4 : 0.8,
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
              mainAxisAlignment: frameStyle == KitWindowFrameStyle.macos
                  ? MainAxisAlignment.start
                  : MainAxisAlignment.end,
              children: <Widget>[
                _dot(frameStyle == KitWindowFrameStyle.macos
                    ? const Color(0xFFFF5F57)
                    : palette.textTertiary),
                const SizedBox(width: 4),
                _dot(frameStyle == KitWindowFrameStyle.macos
                    ? const Color(0xFFFEBC2E)
                    : palette.textTertiary),
                const SizedBox(width: 4),
                _dot(frameStyle == KitWindowFrameStyle.macos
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
