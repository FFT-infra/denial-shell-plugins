import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_settings.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_module_engine/kit_options_ui.dart';
import 'package:denial_services/kit_ipc.dart' show kitIpcSocketPath;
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
        KitSettingsSection(
          title: zh ? '菜单栏右键动作' : 'Top Bar Context Menu',
          note: zh
              ? '为菜单栏右键菜单追加自定义快捷动作，统一使用标准动作注册表。'
              : 'Append custom quick actions to the Top Bar right-click menu.',
          children: const <Widget>[
            KitContextMenuActionsEditor(surface: 'bar'),
          ],
        ),
        KitSettingsSection(
          title: zh ? '程序坞右键动作' : 'Dock Context Menu',
          note: zh
              ? '为程序坞右键菜单追加自定义快捷动作。'
              : 'Append custom quick actions to the Dock right-click menu.',
          children: const <Widget>[
            KitContextMenuActionsEditor(surface: 'dock'),
          ],
        ),
        KitSettingsSection(
          title: zh ? '事件自动化钩子' : 'Event Automation Hooks',
          note: zh
              ? '在电池低电量、工作区切换、媒体播放变化等系统事件触发时自动执行动作；未启用规则时零后台开销。'
              : 'Trigger actions automatically on system events (low battery, workspace switch, media changes). Zero overhead when empty.',
          children: const <Widget>[KitEventHooksEditor()],
        ),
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
      ],
    );
  }
}
