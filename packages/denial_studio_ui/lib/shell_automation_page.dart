import 'dart:async';

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_settings.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart'
    show
        kitPaletteDeployApps,
        kitPaletteDeployUseSymlink,
        kitPaletteExportEnabled,
        kitPaletteExportHook,
        kitPaletteSyncGsettings;
import 'package:denial_module_engine/kit_module_schema.dart'
    show ShellActionEnvelope, shellActions;
import 'package:denial_module_engine/kit_options_ui.dart';
import 'package:denial_services/kit_ipc.dart' show kitIpcSocketPath;
import 'package:denial_services/kit_palette_export.dart'
    show KitPaletteExport, kBuiltinPaletteTemplates;
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter/widgets.dart';

/// Registers the unified `shell.automation` settings page ("Actions & Automation")
/// combining customizable right-click context menu actions (Top Bar & Dock),
/// event-driven automation hooks, 13-app palette export, and live IPC controls.
void registerShellAutomationPage() {
  kitSettingsPages.register(<KitSettingsPage>[
    KitSettingsPage(
      id: 'shell.automation',
      groupId: 'shell',
      order: 109,
      icon: KitIcons.boltFill,
      colour: const Color(0xffff9f0a),
      title: (context) => kitTr(context, 'Actions & Automation'),
      subtitle: (context) => kitIsChinese(context)
          ? '统一配置顶栏与程序坞右键菜单动作、系统事件自动化钩子、13 应用色板模板导出与 IPC 控制接口。'
          : 'Configure right-click menu actions, event automation hooks, 13-app palette templates, and live IPC.',
      keywords: const <String>[
        'automation',
        'actions',
        'context menu',
        'hooks',
        'events',
        'ipc',
        'socket',
        'palette',
        'templates',
        'gsettings',
        'scripting',
        '自动化',
        '右键菜单',
        '事件钩子',
        '色板',
        '模板',
        '脚本',
      ],
      builder: (_) => const ShellAutomationPage(),
    ),
  ]);
}

/// Unified Shell Studio page for context menu actions, event hooks, palette
/// deployment, and IPC.
class ShellAutomationPage extends StatelessWidget {
  const ShellAutomationPage({super.key});

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    return KitSettingsScrollView(
      children: <Widget>[
        KitContextMenuActionsEditor(
          surface: 'bar',
          title: zh ? '菜单栏右键动作' : 'Top Bar Context Menu',
          note: zh
              ? '为菜单栏右键菜单追加自定义快捷动作，统一使用标准动作注册表。'
              : 'Append custom quick actions to the Top Bar right-click menu.',
        ),
        KitContextMenuActionsEditor(
          surface: 'dock',
          title: zh ? '程序坞空白处右键动作' : 'Dock Background Context Menu',
          note: zh
              ? '为右键点击程序坞空白处弹出的菜单追加自定义快捷动作。'
              : 'Append custom quick actions to the Dock background right-click menu.',
        ),
        KitContextMenuActionsEditor(
          surface: 'dock_app',
          title: zh ? '程序坞应用右键动作' : 'Dock App Context Menu',
          note: zh
              ? '为右键点击程序坞应用图标弹出的菜单追加自定义快捷动作，命令支持 {appId} / {appName} / {launchId}。'
              : 'Append custom actions to the per-app Dock right-click menu (commands support {appId}, {appName}, {launchId}).',
        ),
        const KitEventHooksEditor(),
        KitSettingsSection(
          title: zh ? '实时 IPC 接口' : 'Live IPC Server',
          note: zh
              ? '允许外部脚本、快捷键或终端通过 Unix Socket 控制菜单栏、程序坞、预设与自定义模块。'
              : 'Control Top Bar, Dock, presets, and custom modules from external scripts or keybindings over Unix socket.',
          children: <Widget>[
            KitSettingsRow(
              label: zh ? 'Socket 路径' : 'Socket Path',
              note: kitIpcSocketPath(),
              trailing: KitSettingsButton(
                label: zh ? '复制' : 'Copy',
                icon: KitIcons.clipboard,
                onTap: () => Clipboard.setData(
                  ClipboardData(text: kitIpcSocketPath()),
                ),
              ),
            ),
          ],
        ),
        const _PaletteExportSection(),
      ],
    );
  }
}

class _PaletteExportSection extends StatefulWidget {
  const _PaletteExportSection();

  @override
  State<_PaletteExportSection> createState() => _PaletteExportSectionState();
}

class _PaletteExportSectionState extends State<_PaletteExportSection> {
  late final TextEditingController _hookCtrl = TextEditingController(
    text: kitPaletteExportHook.value,
  );
  bool _restoring = false;
  String? _restoreFeedback;

  @override
  void initState() {
    super.initState();
    kitPaletteExportEnabled.addListener(_changed);
    kitPaletteExportHook.addListener(_changed);
    kitPaletteDeployApps.addListener(_changed);
    kitPaletteDeployUseSymlink.addListener(_changed);
    kitPaletteSyncGsettings.addListener(_changed);
  }

  @override
  void dispose() {
    kitPaletteExportEnabled.removeListener(_changed);
    kitPaletteExportHook.removeListener(_changed);
    kitPaletteDeployApps.removeListener(_changed);
    kitPaletteDeployUseSymlink.removeListener(_changed);
    kitPaletteSyncGsettings.removeListener(_changed);
    _hookCtrl.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _toggleDeployApp(String appId) {
    final next = Set<String>.of(kitPaletteDeployApps.value);
    if (!next.add(appId)) {
      next.remove(appId);
    }
    kitPaletteDeployApps.value = next;
  }

  Future<void> _restoreBackup(bool zh) async {
    if (_restoring) return;
    setState(() {
      _restoring = true;
      _restoreFeedback = null;
    });
    var restored = 0;
    try {
      final res = await shellActions.dispatch(
        const ShellActionEnvelope(id: 'palette.restore_backup'),
      );
      final data = res.data;
      if (res.isOk && data != null && data['restored'] is int) {
        restored = data['restored'] as int;
      } else {
        restored = await KitPaletteExport.restoreLastBackup();
      }
    } on Object {
      restored = await KitPaletteExport.restoreLastBackup();
    }
    if (!mounted) return;
    setState(() {
      _restoring = false;
      _restoreFeedback = restored > 0
          ? (zh ? '已恢复 $restored 个备份文件' : 'Restored $restored backed-up files')
          : (zh ? '暂无可恢复的色板备份' : 'No palette backup available to restore');
    });
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final cacheDir = KitPaletteExport.defaultDirectory()?.path;
    final pathLabel = cacheDir != null
        ? '$cacheDir/ (13 apps, colors.json, palette.css)'
        : '~/.cache/denial/ (13 apps, colors.json, palette.css)';
    final selectedApps = kitPaletteDeployApps.value;

    return KitSettingsSection(
      title: zh ? '13 应用动态色板模板引擎' : '13-App Dynamic Palette Engine',
      note: zh
          ? '开启后，壁纸取色或明暗切换时自动生成 Kitty、Alacritty、Ghostty、Foot、WezTerm、GTK3/4、Qt6ct、btop、Fuzzel、Rofi、Hyprland 与 Niri 主题文件，并支持按应用写入 ~/.config 自动时间戳备份与一键回滚。'
          : 'Off by default. Generates Material HCT and 16-color ANSI themes for Kitty, Alacritty, Ghostty, Foot, WezTerm, GTK 3/4, Qt6ct, btop, Fuzzel, Rofi, Hyprland, and Niri with opt-in ~/.config deployment and timestamped rollback.',
      children: <Widget>[
        KitSettingsToggle(
          label: zh ? '启用 13 应用色板导出' : 'Enable 13-app palette export',
          note: pathLabel,
          value: kitPaletteExportEnabled.value,
          onChanged: (v) => kitPaletteExportEnabled.value = v,
        ),
        if (kitPaletteExportEnabled.value) ...<Widget>[
          KitSettingsRow(
            label: zh ? '写入实际配置目录 (~/.config)' : 'Deploy to ~/.config targets',
            note: zh
                ? '仅选中应用会写入实际配置目录，覆盖前自动生成时间戳备份。'
                : 'Only selected apps are written to ~/.config with automatic timestamped backups.',
            trailing: Text(
              zh
                  ? '已选 ${selectedApps.length} / ${kBuiltinPaletteTemplates.length}'
                  : '${selectedApps.length} / ${kBuiltinPaletteTemplates.length} selected',
              style: KitSettingsType.caption(context),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                for (final tpl in kBuiltinPaletteTemplates)
                  KitSettingsChip(
                    label: tpl.label,
                    selected: selectedApps.contains(tpl.appId),
                    onTap: () => _toggleDeployApp(tpl.appId),
                  ),
              ],
            ),
          ),
          KitSettingsToggle(
            label: zh ? '使用符号链接部署' : 'Deploy via symlinks',
            note: zh
                ? '开启后将 ~/.config 目标链接到缓存目录；关闭则执行原子文件复制。'
                : 'Symlinks ~/.config targets to cache files instead of atomic copies.',
            value: kitPaletteDeployUseSymlink.value,
            onChanged: (v) => kitPaletteDeployUseSymlink.value = v,
          ),
          KitSettingsToggle(
            label: zh ? '同步 GNOME 深浅色偏好' : 'Sync GNOME color-scheme (gsettings)',
            note: zh
                ? '主题切换时自动执行 gsettings set org.gnome.desktop.interface color-scheme。'
                : 'Runs gsettings set org.gnome.desktop.interface color-scheme prefer-dark/prefer-light.',
            value: kitPaletteSyncGsettings.value,
            onChanged: (v) => kitPaletteSyncGsettings.value = v,
          ),
          KitSettingsRow(
            label: zh ? '导出后刷新命令（可选）' : 'Post-export command (optional)',
            note: zh
                ? '支持带引号参数与 && 串联命令，安全无 shell 注入。'
                : 'Supports quoted arguments and && command chains.',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                SizedBox(
                  width: 210,
                  child: KitSettingsTextField(
                    controller: _hookCtrl,
                    autofocus: false,
                    maxLength: 240,
                    hint: 'e.g. killall -USR1 kitty && pkill -USR2 btop',
                    onSubmitted: () =>
                        kitPaletteExportHook.value = _hookCtrl.text.trim(),
                  ),
                ),
                const SizedBox(width: 6),
                KitSettingsButton(
                  label: zh ? '保存' : 'Save',
                  onTap: () =>
                      kitPaletteExportHook.value = _hookCtrl.text.trim(),
                ),
              ],
            ),
          ),
          KitSettingsRow(
            label: zh ? '恢复上次备份' : 'Restore Last Backup',
            note: _restoreFeedback ??
                (zh
                    ? '回滚最近一次色板导出前自动备份的缓存与 ~/.config 配置文件。'
                    : 'Rolls back cache and deployed ~/.config files from the latest timestamped backup.'),
            trailing: KitSettingsButton(
              label: _restoring
                  ? (zh ? '恢复中…' : 'Restoring…')
                  : (zh ? '恢复备份' : 'Restore'),
              icon: KitIcons.arrowClockwise,
              onTap: _restoring ? null : () => unawaited(_restoreBackup(zh)),
            ),
          ),
        ],
      ],
    );
  }
}
