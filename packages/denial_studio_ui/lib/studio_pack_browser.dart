import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_runtime.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/kit_tiles.dart' show KitTileSize;
import 'package:denial_module_engine/kit_widgets.dart' show KitWidgetSize;
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';

import 'studio_script_pack_bridge.dart';

/// Filter category for Studio 2.0's Source Switcher / Pack Browser.
enum StudioSourceFilter { all, modules, extensions, shells }

/// Shared live surface preview frame used in Studio's main canvas and `Code / JS`
/// split pane so Bar, Dock, Control Centre, Widget, Island, and Drawer designs
/// preview at realistic host proportions.
class StudioPreviewSurfaceFrame extends StatelessWidget {
  const StudioPreviewSurfaceFrame({
    required this.host,
    required this.tileSize,
    required this.widgetSize,
    required this.child,
    super.key,
  });

  final KitModHost host;
  final KitTileSize tileSize;
  final KitWidgetSize widgetSize;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final boxColor = theme.colors.panelBackground.withValues(alpha: 0.84);
    final radius = style.corner(16);

    return switch (host) {
      KitModHost.bar => Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: boxColor,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: theme.colors.textPrimary.withValues(alpha: 0.14),
          ),
        ),
        child: IntrinsicWidth(child: Center(child: child)),
      ),
      KitModHost.dock => Container(
        height: 52,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: boxColor,
          borderRadius: BorderRadius.circular(style.corner(16)),
          border: Border.all(
            color: theme.colors.textPrimary.withValues(alpha: 0.14),
          ),
        ),
        child: IntrinsicWidth(child: Center(child: child)),
      ),
      KitModHost.controlCenter => Container(
        width: tileSize.w * 78.0 + (tileSize.w - 1) * 10,
        constraints: BoxConstraints(minHeight: tileSize.h * 72.0),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: boxColor,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(
            color: theme.colors.textPrimary.withValues(alpha: 0.14),
          ),
        ),
        child: child,
      ),
      KitModHost.widget => Container(
        width: widgetSize == KitWidgetSize.small ? 184 : 340,
        constraints: BoxConstraints(
          minHeight: widgetSize == KitWidgetSize.large ? 220 : 140,
        ),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: boxColor,
          borderRadius: BorderRadius.circular(style.corner(20)),
          border: Border.all(
            color: theme.colors.textPrimary.withValues(alpha: 0.14),
          ),
        ),
        child: child,
      ),
      KitModHost.island => Container(
        width: 340,
        constraints: const BoxConstraints(minHeight: 112),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: boxColor,
          borderRadius: BorderRadius.circular(style.corner(26)),
          border: Border.all(
            color: theme.colors.textPrimary.withValues(alpha: 0.16),
          ),
        ),
        child: child,
      ),
      KitModHost.drawer => Container(
        width: 340,
        constraints: const BoxConstraints(minHeight: 320),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: boxColor,
          borderRadius: BorderRadius.circular(style.corner(20)),
          border: Border.all(
            color: theme.colors.textPrimary.withValues(alpha: 0.14),
          ),
        ),
        child: child,
      ),
    };
  }
}

/// Source Switcher / Pack Browser rendered in `KitModStudioPage` Gallery so
/// authors can open either visual `KitModSpec` modules or cloned QuickJS
/// `.js` shell/extension packs directly in Studio 2.0.
class StudioPackBrowserSection extends StatefulWidget {
  const StudioPackBrowserSection({
    required this.onOpenPack,
    required this.onOpenModule,
    super.key,
  });

  final ValueChanged<ScriptPackMeta> onOpenPack;
  final ValueChanged<KitModSpec> onOpenModule;

  @override
  State<StudioPackBrowserSection> createState() =>
      _StudioPackBrowserSectionState();
}

class _StudioPackBrowserSectionState extends State<StudioPackBrowserSection> {
  StudioSourceFilter _filter = StudioSourceFilter.all;

  @override
  void initState() {
    super.initState();
    shellScriptManager.addListener(_changed);
    shellManifestRegistry.addListener(_changed);
    kitModules.addListener(_changed);
  }

  @override
  void dispose() {
    shellScriptManager.removeListener(_changed);
    shellManifestRegistry.removeListener(_changed);
    kitModules.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final allPacks = shellScriptManager.discoveredPacks();
    final snap = shellScriptManager.statusSnapshot();
    final runtimePacks = <String, Map<String, Object?>>{};
    if (snap['packs'] is List) {
      for (final raw in snap['packs'] as List) {
        if (raw is Map && raw['id'] is String) {
          runtimePacks[raw['id'] as String] = <String, Object?>{
            for (final e in raw.entries)
              if (e.key is String) e.key as String: e.value,
          };
        }
      }
    }

    final extPacks = allPacks
        .where((p) => p.mode != ScriptPackMode.shell)
        .toList(growable: false);
    final shellPacks = allPacks
        .where((p) => p.mode == ScriptPackMode.shell)
        .toList(growable: false);
    final modules = kitModules.all;

    final showPacks = _filter != StudioSourceFilter.modules;
    final showExt =
        _filter == StudioSourceFilter.all ||
        _filter == StudioSourceFilter.extensions;
    final showShell =
        _filter == StudioSourceFilter.all ||
        _filter == StudioSourceFilter.shells;
    final showModules =
        _filter == StudioSourceFilter.all ||
        _filter == StudioSourceFilter.modules;

    final visiblePacks = <ScriptPackMeta>[
      if (showShell) ...shellPacks,
      if (showExt) ...extPacks,
    ];

    return KitSettingsSection(
      title: zh
          ? '源码与扩展包浏览器 (${allPacks.length} 脚本包 / ${modules.length} 模块)'
          : 'SOURCE SWITCHER & PACK BROWSER (${allPacks.length} Packs, ${modules.length} Modules)',
      note: zh
          ? '直接打开 shells/<id>/ 克隆壳包、extensions/<id>/ QuickJS 扩展或可视化 KitModSpec 模块。'
          : 'Open cloned shells/<id>/ packs, QuickJS extensions/<id>/ packs, or visual KitModSpec modules.',
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              KitSettingsChip(
                label: zh ? '全部来源' : 'All Sources',
                selected: _filter == StudioSourceFilter.all,
                onTap: () => setState(() => _filter = StudioSourceFilter.all),
              ),
              KitSettingsChip(
                label: zh
                    ? '克隆壳包 (${shellPacks.length})'
                    : 'Shell Packs (${shellPacks.length})',
                selected: _filter == StudioSourceFilter.shells,
                onTap: () => setState(() => _filter = StudioSourceFilter.shells),
              ),
              KitSettingsChip(
                label: zh
                    ? 'QuickJS 扩展 (${extPacks.length})'
                    : 'Extensions (${extPacks.length})',
                selected: _filter == StudioSourceFilter.extensions,
                onTap: () =>
                    setState(() => _filter = StudioSourceFilter.extensions),
              ),
              KitSettingsChip(
                label: zh
                    ? '可视化模块 (${modules.length})'
                    : 'Visual Modules (${modules.length})',
                selected: _filter == StudioSourceFilter.modules,
                onTap: () =>
                    setState(() => _filter = StudioSourceFilter.modules),
              ),
            ],
          ),
        ),
        if (showPacks && visiblePacks.isEmpty)
          KitSettingsRow(
            label: zh ? '未发现 QuickJS 脚本包' : 'No QuickJS script packs found',
            note: zh
                ? '可在扩展管理或下方「克隆外壳为 JS 包」创建脚本包，或使用右上角「导出完整表面」。'
                : 'Install or clone a pack in Extensions, or export a module to extensions/<id>/.',
            trailing: const SizedBox.shrink(),
          ),
        if (showPacks)
          for (final pack in visiblePacks)
            () {
              final info = runtimePacks[pack.id];
              final status = !pack.enabled
                  ? (zh ? '已禁用' : 'Disabled')
                  : (info?['status']?.toString() ?? 'idle');
              final err = info?['error']?.toString();
              final surfCount = info?['surfaces'] is num
                  ? (info!['surfaces'] as num).toInt()
                  : 0;
              final kindTag = pack.mode == ScriptPackMode.shell
                  ? (zh ? 'JS 壳包' : 'Shell Pack')
                  : pack.mode == ScriptPackMode.service
                  ? (zh ? '后台服务' : 'Service')
                  : (zh ? 'QuickJS 扩展' : 'Extension');
              final displayName = zh && pack.zhName.isNotEmpty
                  ? pack.zhName
                  : pack.name;
              return KitSettingsRow(
                leading: Icon(
                  pack.mode == ScriptPackMode.shell
                      ? Icons.layers_rounded
                      : Icons.code_rounded,
                  size: 17,
                  color: err != null && err.isNotEmpty
                      ? const Color(0xffff453a)
                      : accent,
                ),
                label: '$displayName (${pack.id})',
                note: err != null && err.isNotEmpty
                    ? '$kindTag | $status | $err'
                    : '$kindTag | $status | ${zh ? '挂载表面' : 'Surfaces'}: $surfCount',
                onTap: () => widget.onOpenPack(pack),
                trailing: KitSettingsButton(
                  label: zh ? '在工坊中编辑' : 'Open in Studio',
                  icon: Icons.edit_note_rounded,
                  primary: true,
                  onTap: () => widget.onOpenPack(pack),
                ),
              );
            }(),
        if (showModules && _filter == StudioSourceFilter.modules)
          if (modules.isEmpty)
            KitSettingsRow(
              label: zh ? '暂无可视化模块' : 'No saved visual modules',
              trailing: const SizedBox.shrink(),
            )
          else
            for (final spec in modules)
              KitSettingsRow(
                leading: Icon(
                  kitModIconForName(spec.icon),
                  size: 17,
                  color: accent,
                ),
                label: spec.name,
                note: spec.id,
                onTap: () => widget.onOpenModule(spec),
                trailing: KitSettingsButton(
                  label: zh ? '编辑模块' : 'Edit Module',
                  onTap: () => widget.onOpenModule(spec),
                ),
              ),
      ],
    );
  }
}

/// Compact source switcher & bidirectional pack sync bar displayed inside the
/// Studio Editor header.
class StudioActiveSourceBar extends StatelessWidget {
  const StudioActiveSourceBar({
    required this.draft,
    required this.session,
    required this.selectedSurfaceId,
    required this.selectedSubpageId,
    required this.onSelectPackSurface,
    required this.onLoadFromPack,
    required this.onApplyToPack,
    required this.onSwitchToPack,
    required this.onSwitchToModule,
    this.onOpenCodeTab,
    this.onDetachPack,
    super.key,
  });

  final KitModSpec draft;
  final StudioScriptPackSession? session;
  final String? selectedSurfaceId;
  final String? selectedSubpageId;
  final ValueChanged<StudioPackSurfaceOption> onSelectPackSurface;
  final VoidCallback onLoadFromPack;
  final VoidCallback onApplyToPack;
  final ValueChanged<ScriptPackMeta> onSwitchToPack;
  final ValueChanged<KitModSpec> onSwitchToModule;
  final VoidCallback? onOpenCodeTab;
  final VoidCallback? onDetachPack;

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final packs = shellScriptManager.discoveredPacks();
    final modules = kitModules.all;
    final activeSession = session;
    final isCodeOwned = activeSession != null && activeSession.isCodeOwned;
    final surfaceOpts = activeSession?.surfaceOptions() ??
        const <StudioPackSurfaceOption>[];

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: theme.colors.textPrimary.withValues(
          alpha: theme.brightness == Brightness.dark ? 0.05 : 0.035,
        ),
        borderRadius: BorderRadius.circular(style.corner(12)),
        border: Border.all(
          color: activeSession != null
              ? accent.withValues(alpha: 0.35)
              : theme.colors.textPrimary.withValues(alpha: 0.10),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Icon(
                activeSession != null ? Icons.code_rounded : Icons.widgets_rounded,
                size: 15,
                color: accent,
              ),
              Text(
                activeSession != null
                    ? (zh
                          ? '当前编辑脚本包: ${activeSession.meta.id} (${activeSession.status})'
                          : 'Active JS Pack: ${activeSession.meta.id} (${activeSession.status})')
                    : (zh
                          ? '当前编辑模块: ${draft.id}'
                          : 'Active Visual Module: ${draft.id}'),
                style: KitSettingsType.caption(
                  context,
                  color: theme.colors.textPrimary,
                ).copyWith(fontWeight: FontWeight.w600),
              ),
              if (activeSession != null) ...<Widget>[
                KitSettingsButton(
                  label: zh ? '从脚本包载入组件树' : 'Load Live Surface Tree',
                  icon: Icons.download_rounded,
                  onTap: onLoadFromPack,
                ),
                if (isCodeOwned)
                  KitSettingsButton(
                    label: zh ? '前往 Code / JS 编辑' : 'Edit in Code / JS',
                    icon: Icons.code_rounded,
                    primary: true,
                    onTap: onOpenCodeTab,
                  )
                else
                  KitSettingsButton(
                    label: zh ? '同步回脚本包' : 'Apply Visual Tree to Pack',
                    icon: Icons.upload_rounded,
                    primary: true,
                    onTap: onApplyToPack,
                  ),
                if (onDetachPack != null)
                  KitSettingsButton(
                    label: zh ? '仅编辑模块副本' : 'Detach Pack',
                    onTap: onDetachPack,
                  ),
              ],
            ],
          ),
          if (isCodeOwned) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              zh
                  ? '代码托管 JS 包 (codeOwned)：表面结构由 JS 动态生成，请在 Code / JS 标签页编辑，不支持双向写回 surfaces.json。'
                  : 'Code-Owned JS Pack: surfaces are dynamically generated in JS; edit in Code / JS (visual tree write-back disabled).',
              style: KitSettingsType.note(context, color: accent),
            ),
          ],
          if (activeSession != null && surfaceOpts.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                Text(
                  zh ? '包内表面:' : 'Pack Surface:',
                  style: KitSettingsType.note(context),
                ),
                for (final opt in surfaceOpts)
                  KitSettingsChip(
                    label: opt.displayId,
                    selected:
                        opt.surfaceId == selectedSurfaceId &&
                        opt.subpageId == selectedSubpageId,
                    onTap: () => onSelectPackSurface(opt),
                  ),
              ],
            ),
          ],
          if (packs.isNotEmpty || modules.length > 1) ...<Widget>[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                Text(
                  zh ? '快速切换来源:' : 'Quick Switch:',
                  style: KitSettingsType.note(context),
                ),
                for (final p in packs.take(6))
                  KitSettingsChip(
                    label: p.id,
                    icon: p.mode == ScriptPackMode.shell
                        ? Icons.layers_outlined
                        : Icons.code_rounded,
                    selected: activeSession?.meta.id == p.id,
                    onTap: () => onSwitchToPack(p),
                  ),
                for (final m in modules.take(6))
                  KitSettingsChip(
                    label: m.name,
                    selected: activeSession == null && draft.id == m.id,
                    onTap: () => onSwitchToModule(m),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
