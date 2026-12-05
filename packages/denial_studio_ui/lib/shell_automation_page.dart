import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_settings.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart'
    show kitPaletteExportEnabled, kitPaletteExportHook;
import 'package:denial_module_engine/kit_options_ui.dart';
import 'package:denial_services/kit_ipc.dart' show kitIpcSocketPath;
import 'package:denial_services/kit_palette_export.dart' show KitPaletteExport;
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter/widgets.dart';

/// Registers the unified `shell.automation` settings page ("Actions & Automation")
/// combining customizable right-click context menu actions (Top Bar & Dock),
/// event-driven automation hooks, and live IPC socket controls.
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
          ? '统一配置顶栏与程序坞右键菜单动作、系统事件自动化钩子与 IPC 控制接口。'
          : 'Configure right-click menu actions for Top Bar and Dock, event automation hooks, and live IPC.',
      keywords: const <String>[
        'automation',
        'actions',
        'context menu',
        'hooks',
        'events',
        'ipc',
        'socket',
        'scripting',
        '自动化',
        '右键菜单',
        '事件钩子',
        '脚本',
      ],
      builder: (_) => const ShellAutomationPage(),
    ),
  ]);
}

/// Unified Shell Studio page for context menu actions, event hooks, and IPC.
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

  @override
  void initState() {
    super.initState();
    kitPaletteExportEnabled.addListener(_changed);
    kitPaletteExportHook.addListener(_changed);
  }

  @override
  void dispose() {
    kitPaletteExportEnabled.removeListener(_changed);
    kitPaletteExportHook.removeListener(_changed);
    _hookCtrl.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final cacheDir = KitPaletteExport.defaultDirectory()?.path;
    final pathLabel = cacheDir != null
        ? '$cacheDir/palette.json | palette.css'
        : 'palette.json | palette.css';
    return KitSettingsSection(
      title: zh ? '可选主题色板导出' : 'Opt-In Theme Palette Export',
      note: zh
          ? '开启后，壁纸取色或风格切换时将当前语义色板写入本地 JSON 与 CSS 文件，默认关闭。'
          : 'Off by default. When enabled, writes active semantic palette tokens to JSON & CSS files on theme/wallpaper updates.',
      children: <Widget>[
        KitSettingsToggle(
          label: zh ? '自动导出实时色板文件' : 'Export live palette JSON & CSS',
          note: pathLabel,
          value: kitPaletteExportEnabled.value,
          onChanged: (v) => kitPaletteExportEnabled.value = v,
        ),
        if (kitPaletteExportEnabled.value)
          KitSettingsRow(
            label: zh ? '导出后刷新命令（可选）' : 'Post-export command (optional)',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                SizedBox(
                  width: 210,
                  child: KitSettingsTextField(
                    controller: _hookCtrl,
                    autofocus: false,
                    maxLength: 200,
                    hint: 'e.g. killall -USR1 kitty',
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
      ],
    );
  }
}
