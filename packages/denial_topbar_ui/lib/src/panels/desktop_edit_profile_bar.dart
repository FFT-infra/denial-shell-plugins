import 'package:denial_design/glass_card.dart';
import 'package:denial_design/kit_controls.dart';
import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_material.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_preferences.dart';
import '../bar_settings.dart';
import '../surface/shell_desktop_widgets_store.dart';

/// Captures a pure structural [ShellLayoutProfile] snapshot from the active
/// bar, dock, surface instances, monitor overrides, panel layout, and desktop
/// widgets without saving color palettes, themes, or wallpapers.
Map<String, Object?> captureShellLayoutProfileSnapshot({
  required BarSettings barSettings,
}) {
  final dock = shellSurfaceRuntime.dockRuntime();
  return ShellLayoutProfile.sanitizeSnapshot(<String, Object?>{
    'barModeKey': shellSurfaceRuntime.barMode.key,
    'dockEnabled': kitDockEnabled.value,
    'barLayout': barSettings.layoutJson(),
    'dockLayout': <String, Object?>{...?dock.layout},
    'dockExtraState': <String, Object?>{...dock.extras},
    'surfaceInstances': shellSurfaceInstances.toJsonList(),
    'monitorOverrides': <String, Object?>{
      'monitorSyncEnabled': kitMonitorSyncEnabled.value,
      'barMonitorScope': kitBarMonitorScope.value.name,
      'barMonitorOverrides': <String, Object?>{
        for (final e in kitBarMonitorOverrides.value.entries)
          e.key: e.value.toJson(),
      },
      'dockMonitorOverrides': <String, Object?>{
        for (final e in kitDockMonitorOverrides.value.entries)
          e.key: e.value.toJson(),
      },
      'islandMonitorOverrides': <String, Object?>{
        for (final e in kitIslandMonitorOverrides.value.entries)
          e.key: e.value.toJson(),
      },
    },
    'desktopWidgets': snapshotUserDesktopWidgetsJson(),
    'desktopGeo': snapshotAllDesktopSurfaceGeo(),
    'panelLayoutState': <String, Object?>{
      'controls': List<String>.of(barSettings.controls),
      'tileSizes': List<String>.of(barSettings.tileSizes),
      'widgets': List<String>.of(barSettings.widgets),
      'ncWidgetColumns': barSettings.ncWidgetColumns,
      'statusOrder': List<String>.of(barSettings.statusOrder),
      'ncShowDndToggle': barSettings.ncShowDndToggle,
      'ncShowFilterBar': barSettings.ncShowFilterBar,
    },
  });
}

/// Applies monitor overrides from a serialized snapshot map if keys exist.
void restoreMonitorOverridesSnapshot(Map<String, Object?> raw) {
  if (raw.containsKey('monitorSyncEnabled') &&
      raw['monitorSyncEnabled'] is bool) {
    kitMonitorSyncEnabled.value = raw['monitorSyncEnabled'] as bool;
  }
  if (raw.containsKey('barMonitorScope')) {
    kitBarMonitorScope.value = KitMonitorScope.parse(raw['barMonitorScope']);
  }
  if (raw['barMonitorOverrides'] is Map) {
    final map = raw['barMonitorOverrides'] as Map;
    kitBarMonitorOverrides.value = <String, KitBarMonitorOverride>{
      for (final e in map.entries)
        if (e.key != null)
          e.key.toString(): KitBarMonitorOverride.fromJson(e.value),
    };
  }
  if (raw['dockMonitorOverrides'] is Map) {
    final map = raw['dockMonitorOverrides'] as Map;
    kitDockMonitorOverrides.value = <String, KitDockMonitorOverride>{
      for (final e in map.entries)
        if (e.key != null)
          e.key.toString(): KitDockMonitorOverride.fromJson(e.value),
    };
  }
  if (raw['islandMonitorOverrides'] is Map) {
    final map = raw['islandMonitorOverrides'] as Map;
    kitIslandMonitorOverrides.value = <String, KitIslandMonitorOverride>{
      for (final e in map.entries)
        if (e.key != null)
          e.key.toString(): KitIslandMonitorOverride.fromJson(e.value),
    };
  }
}

/// Applies ONLY structural layout domains from [profile], preserving user
/// color palette, look/theme, and wallpaper untouched.
void applyShellLayoutProfileSnapshot(
  WidgetRef ref,
  ShellLayoutProfile profile,
) {
  final snap = profile.snapshot;
  if (snap['barModeKey'] is String) {
    shellSurfaceRuntime.setBarMode(
      KitBarMode.parse(snap['barModeKey'] as String),
    );
  }
  if (snap['dockEnabled'] is bool) {
    kitDockEnabled.value = snap['dockEnabled'] as bool;
  }
  final barLayout = snap['barLayout'];
  final panelLayout = snap['panelLayoutState'];
  if (barLayout is Map || panelLayout is Map) {
    ref.read(barSettingsProvider.notifier).save((cur) {
      var next = cur;
      if (barLayout is Map) {
        next = next.withLayout(barLayout.cast<String, Object?>());
      }
      if (panelLayout is Map && panelLayout.isNotEmpty) {
        next = next.applyBundle(panelLayout.cast<String, Object?>());
      }
      return next;
    });
  }
  final dockLayout = snap['dockLayout'];
  final dockExtras = snap['dockExtraState'];
  final mergedDock = <String, Object?>{
    if (dockLayout is Map) ...dockLayout.cast<String, Object?>(),
    if (dockExtras is Map) ...dockExtras.cast<String, Object?>(),
  };
  if (mergedDock.isNotEmpty) {
    shellSurfaceRuntime.dockRuntime().apply(mergedDock);
  }
  if (snap['surfaceInstances'] is List) {
    shellSurfaceInstances.loadFromJson(snap['surfaceInstances'], persist: true);
  }
  if (snap['monitorOverrides'] is Map) {
    restoreMonitorOverridesSnapshot(
      (snap['monitorOverrides'] as Map).cast<String, Object?>(),
    );
  }
  if (snap['desktopWidgets'] is List) {
    final list = <Map<String, Object?>>[
      for (final entry in snap['desktopWidgets'] as List)
        if (entry is Map) entry.cast<String, Object?>(),
    ];
    restoreUserDesktopWidgetsJson(list);
  }
  if (snap['desktopGeo'] is Map) {
    restoreAllDesktopSurfaceGeo(
      (snap['desktopGeo'] as Map).cast<String, Object?>(),
    );
  }
  shellLayoutProfiles.markActive(profile.id);
}

/// Top contextual floating toolbar inside [DesktopEditOverlay].
class DesktopEditFloatingToolbar extends StatelessWidget {
  const DesktopEditFloatingToolbar({
    required this.isWidgets,
    required this.gridEnabled,
    required this.customizeMenuOpen,
    required this.profilesMenuOpen,
    required this.canUndo,
    required this.canRedo,
    required this.isDirty,
    required this.onToggleWidgets,
    required this.onToggleGrid,
    required this.onToggleCustomizeMenu,
    required this.onToggleProfilesMenu,
    required this.onSnapStart,
    required this.onSnapUpdate,
    required this.onSnapEnd,
    required this.onSnapCancel,
    required this.onUndo,
    required this.onRedo,
    required this.onRevert,
    required this.onClose,
    super.key,
  });

  final bool isWidgets;
  final bool gridEnabled;
  final bool customizeMenuOpen;
  final bool profilesMenuOpen;
  final bool canUndo;
  final bool canRedo;
  final bool isDirty;
  final VoidCallback onToggleWidgets;
  final VoidCallback onToggleGrid;
  final VoidCallback onToggleCustomizeMenu;
  final VoidCallback onToggleProfilesMenu;
  final GestureDragStartCallback onSnapStart;
  final GestureDragUpdateCallback onSnapUpdate;
  final GestureDragEndCallback onSnapEnd;
  final VoidCallback onSnapCancel;
  final VoidCallback onUndo;
  final VoidCallback onRedo;
  final VoidCallback onRevert;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);

    return GlassCard(
      radius: 18,
      tier: KitTier.popover,
      minOpacity: theme.brightness == Brightness.dark ? 0.62 : 0.72,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        child: Wrap(
          spacing: 7,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(
                    Icons.dashboard_customize_rounded,
                    size: 14,
                    color: accent,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    zh ? '桌面编辑模式' : 'Desktop Edit Mode',
                    style: KitSettingsType.caption(
                      context,
                      color: accent,
                    ).copyWith(fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
            KitSettingsChip(
              label: zh ? '添加桌面小组件' : 'Add Widget',
              icon: Icons.add_box_outlined,
              selected: isWidgets,
              onTap: onToggleWidgets,
            ),
            KitSettingsChip(
              label: zh ? '网格对齐' : 'Grid',
              icon: Icons.grid_4x4_rounded,
              selected: gridEnabled,
              onTap: onToggleGrid,
            ),
            KitSettingsButton(
              label: zh ? '空间配置档 ▾' : 'Layouts ▾',
              icon: Icons.layers_outlined,
              primary: profilesMenuOpen,
              onTap: onToggleProfilesMenu,
            ),
            KitSettingsButton(
              label: zh ? '定制面板 ▾' : 'Customize ▾',
              icon: Icons.tune_rounded,
              primary: customizeMenuOpen,
              onTap: onToggleCustomizeMenu,
            ),
            if (!isWidgets)
              GestureDetector(
                onPanStart: onSnapStart,
                onPanUpdate: onSnapUpdate,
                onPanEnd: onSnapEnd,
                onPanCancel: onSnapCancel,
                child: MouseRegion(
                  cursor: SystemMouseCursors.grab,
                  child: Container(
                    height: 30,
                    padding: const EdgeInsets.symmetric(horizontal: 9),
                    decoration: BoxDecoration(
                      color: theme.colors.textPrimary.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(style.corner(8)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          Icons.open_with_rounded,
                          size: 13.5,
                          color: theme.colors.textSecondary,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          zh ? '拖边停靠' : 'Snap Edge',
                          style: KitSettingsType.caption(
                            context,
                            color: theme.colors.textPrimary,
                          ).copyWith(fontWeight: FontWeight.w500),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            KitSettingsButton(
              label: zh ? '撤销' : 'Undo',
              icon: Icons.undo_rounded,
              onTap: canUndo ? onUndo : null,
            ),
            KitSettingsButton(
              label: zh ? '重做' : 'Redo',
              icon: Icons.redo_rounded,
              onTap: canRedo ? onRedo : null,
            ),
            if (isDirty)
              KitSettingsButton(
                label: zh ? '还原' : 'Revert',
                onTap: onRevert,
              ),
            KitSettingsButton(
              label: zh ? '完成' : 'Done',
              primary: true,
              onTap: onClose,
            ),
          ],
        ),
      ),
    );
  }
}

/// Dropdown popover inside [DesktopEditOverlay] for switching, saving,
/// renaming, and deleting spatial layout profiles without touching theme/colors.
class DesktopLayoutProfilesMenu extends StatefulWidget {
  const DesktopLayoutProfilesMenu({
    required this.onApplyProfile,
    required this.onSaveCurrentAs,
    super.key,
  });

  final ValueChanged<ShellLayoutProfile> onApplyProfile;
  final ValueChanged<String> onSaveCurrentAs;

  @override
  State<DesktopLayoutProfilesMenu> createState() =>
      _DesktopLayoutProfilesMenuState();
}

class _DesktopLayoutProfilesMenuState extends State<DesktopLayoutProfilesMenu> {
  final TextEditingController _nameCtrl = TextEditingController();
  String? _renamingId;
  final TextEditingController _renameCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    shellLayoutProfiles.addListener(_onChanged);
  }

  @override
  void dispose() {
    shellLayoutProfiles.removeListener(_onChanged);
    _nameCtrl.dispose();
    _renameCtrl.dispose();
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  void _submitNew() {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) return;
    _nameCtrl.clear();
    widget.onSaveCurrentAs(name);
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final profiles = shellLayoutProfiles.profiles;
    final activeId = shellLayoutProfiles.activeProfileId;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: GlassCard(
        radius: 16,
        tier: KitTier.popover,
        minOpacity: theme.brightness == Brightness.dark ? 0.72 : 0.84,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                zh
                    ? '空间布局配置档（仅切换布局，保留配色与壁纸）'
                    : 'Spatial Layout Profiles (Preserves Palette & Wallpaper)',
                style: KitSettingsType.sectionTitle(context),
              ),
              const SizedBox(height: 8),
              for (final p in profiles)
                _ProfileMenuRow(
                  profile: p,
                  active: activeId == p.id,
                  renaming: _renamingId == p.id,
                  renameController: _renameCtrl,
                  zh: zh,
                  accent: accent,
                  onApply: () => widget.onApplyProfile(p),
                  onStartRename: p.builtIn
                      ? null
                      : () {
                          _renameCtrl.text = p.name;
                          setState(() => _renamingId = p.id);
                        },
                  onCommitRename: () {
                    shellLayoutProfiles.renameProfile(p.id, _renameCtrl.text);
                    setState(() => _renamingId = null);
                  },
                  onDelete: p.builtIn
                      ? null
                      : () => shellLayoutProfiles.deleteProfile(p.id),
                ),
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  Expanded(
                    child: KitTextField(
                      controller: _nameCtrl,
                      hintText: zh
                          ? '保存当前布局为新配置档...'
                          : 'Save current layout as...',
                      onSubmitted: (_) => _submitNew(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  KitSettingsButton(
                    label: zh ? '保存' : 'Save',
                    primary: true,
                    onTap: _submitNew,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileMenuRow extends StatelessWidget {
  const _ProfileMenuRow({
    required this.profile,
    required this.active,
    required this.renaming,
    required this.renameController,
    required this.zh,
    required this.accent,
    required this.onApply,
    required this.onStartRename,
    required this.onCommitRename,
    required this.onDelete,
  });

  final ShellLayoutProfile profile;
  final bool active;
  final bool renaming;
  final TextEditingController renameController;
  final bool zh;
  final Color accent;
  final VoidCallback onApply;
  final VoidCallback? onStartRename;
  final VoidCallback onCommitRename;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Pressable(
        onTap: renaming ? () {} : onApply,
        wash: true,
        shape: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: active
                ? accent.withValues(alpha: 0.14)
                : theme.colors.textPrimary.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(10),
            border: active
                ? Border.all(color: accent.withValues(alpha: 0.55), width: 1.0)
                : null,
          ),
          child: Row(
            children: <Widget>[
              Icon(
                active ? Icons.check_circle_rounded : Icons.layers_outlined,
                size: 14,
                color: active ? accent : theme.colors.textSecondary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: renaming
                    ? KitTextField(
                        controller: renameController,
                        onSubmitted: (_) => onCommitRename(),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            profile.localizedName(chinese: zh),
                            style: KitSettingsType.rowLabel(context).copyWith(
                              fontSize: 12.5,
                              fontWeight: active
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                            ),
                          ),
                          if (profile
                              .localizedDescription(chinese: zh)
                              .isNotEmpty)
                            Text(
                              profile.localizedDescription(chinese: zh),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: KitSettingsType.caption(context),
                            ),
                        ],
                      ),
              ),
              if (renaming)
                KitSettingsButton(
                  label: zh ? '确认' : 'OK',
                  onTap: onCommitRename,
                )
              else ...<Widget>[
                if (onStartRename != null)
                  Pressable(
                    onTap: onStartRename!,
                    wash: true,
                    shape: BorderRadius.circular(6),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(
                        Icons.edit_outlined,
                        size: 13,
                        color: theme.colors.textSecondary,
                      ),
                    ),
                  ),
                if (onDelete != null)
                  Pressable(
                    onTap: onDelete!,
                    wash: true,
                    shape: BorderRadius.circular(6),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(
                        KitIcons.trash,
                        size: 13,
                        color: const Color(0xffff453a),
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Reusable Spatial Layout Profiles card embedded in Shell Settings (`shell.bar`).
class ShellLayoutProfilesCard extends ConsumerStatefulWidget {
  const ShellLayoutProfilesCard({super.key});

  @override
  ConsumerState<ShellLayoutProfilesCard> createState() =>
      _ShellLayoutProfilesCardState();
}

class _ShellLayoutProfilesCardState
    extends ConsumerState<ShellLayoutProfilesCard> {
  final TextEditingController _nameCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    shellLayoutProfiles.addListener(_onChanged);
  }

  @override
  void dispose() {
    shellLayoutProfiles.removeListener(_onChanged);
    _nameCtrl.dispose();
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  void _saveCurrent() {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) return;
    final bar = ref.read(barSettingsProvider).value ?? BarSettings.defaults;
    shellLayoutProfiles.saveProfile(
      name: name,
      snapshot: captureShellLayoutProfileSnapshot(barSettings: bar),
    );
    _nameCtrl.clear();
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final activeId = shellLayoutProfiles.activeProfileId;

    return KitSettingsSection(
      title: zh ? '空间布局配置档' : 'Spatial Layout Profiles',
      note: zh
          ? '切换多屏、顶栏、程序坞与桌面小组件布局，同时保留当前配色、外观主题与壁纸不变。'
          : 'Switch multi-display, bar, dock, and widget layouts while keeping your current palette, theme, and wallpaper untouched.',
      children: <Widget>[
        for (final p in shellLayoutProfiles.profiles)
          KitSettingsRow(
            label: p.localizedName(chinese: zh),
            note: p.localizedDescription(chinese: zh),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                KitSettingsButton(
                  label: activeId == p.id
                      ? (zh ? '已应用' : 'Active')
                      : (zh ? '应用' : 'Apply'),
                  primary: activeId == p.id,
                  onTap: () => applyShellLayoutProfileSnapshot(ref, p),
                ),
                if (!p.builtIn) ...<Widget>[
                  const SizedBox(width: 6),
                  KitSettingsButton(
                    label: zh ? '删除' : 'Delete',
                    danger: true,
                    onTap: () => shellLayoutProfiles.deleteProfile(p.id),
                  ),
                ],
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
          child: Row(
            children: <Widget>[
              Expanded(
                child: KitTextField(
                  controller: _nameCtrl,
                  hintText: zh
                      ? '输入配置档名称并保存当前布局...'
                      : 'Name to save current spatial layout...',
                  onSubmitted: (_) => _saveCurrent(),
                ),
              ),
              const SizedBox(width: 8),
              KitSettingsButton(
                label: zh ? '保存当前布局' : 'Save Current',
                primary: true,
                onTap: _saveCurrent,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
