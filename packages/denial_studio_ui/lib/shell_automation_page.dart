import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_module_engine/kit_options_ui.dart';
import 'package:denial_services/kit_ipc.dart' show kitIpcSocketPath;
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter/widgets.dart';

import 'src/system_window_rules_hotcorners_card.dart';

/// Canonical Actions, Context Menus, Event Hooks & Live IPC tab rendered
/// inside `shell.system` (`Tab 3: automation`).
///
/// This is the SINGLE canonical home across the entire settings window for:
/// - Top Bar right-click menu actions
/// - Dock background & per-app right-click menu actions
/// - Shell Event Automation Hooks
/// - Live Unix-socket IPC interface
class ShellAutomationTab extends StatelessWidget {
  const ShellAutomationTab({super.key});

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    return KitSettingsScrollView(
      children: <Widget>[
        const SystemWindowRulesAndHotCornersSections(),
        KitSettingsAnchor(
          anchorId: 'system.shortcuts',
          child: KitContextMenuActionsEditor(
            surface: 'bar',
            title: zh ? '状态栏右键动作' : 'Status Bar Context Menu',
            note: zh
                ? '为状态栏右键菜单追加自定义快捷动作，统一使用标准动作注册表。'
                : 'Append custom quick actions to the Status Bar right-click menu.',
          ),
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
        KitSettingsAdvancedSection(
          title: zh ? '高级与开发者' : 'Advanced & Developer',
          subtitle: zh
              ? '事件自动化钩子与本地命令行 IPC 控制接口'
              : 'Event automation hooks and local Unix socket IPC',
          icon: Icons.terminal_rounded,
          children: <Widget>[
            const KitEventHooksEditor(),
            KitSettingsSection(
              title: zh ? '实时 IPC 接口' : 'Live IPC Server',
              note: zh
                  ? '允许外部脚本、快捷键或终端通过 Unix Socket 控制顶栏、程序坞、预设与自定义模块。'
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
                KitSettingsRow(
                  label: zh ? '常用命令示例' : 'Quick Command Reference',
                  note:
                      'preset mac | panel settings shell.system#display | script status | theme toggle | editmode toggle',
                  trailing: Text('IPC', style: KitSettingsType.caption(context)),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}
