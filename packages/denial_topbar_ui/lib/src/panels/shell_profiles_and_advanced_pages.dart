/// Flat Settings sections 6 (`launcher`), 8 (`profiles`), and 9 (`advanced`).
///
/// - `ShellLauncherShortcutsPage`: Omni Launcher behavior + right-click context
///   menus + shortcuts.
/// - `ShellProfilesBackupPage`: 4 curated flagship profiles + single-file JSON
///   profile export/import/diff preview + modified settings inspector & reset.
/// - `ShellAdvancedPage`: Quiet QuickJS Custom Scripts folder (`~/.config/denial/plugins/`),
///   Live Unix-socket IPC, Event Hooks, and Host `denial-settings` deep links
///   (zero fake plugin store, zero visual node IDE).
library;

import 'dart:async';
import 'dart:io';

import 'package:denial_design/kit_controls.dart';
import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_setting_schema.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_store.dart';
import 'package:denial_module_engine/kit_options_ui.dart';
import 'package:denial_module_engine/kit_presets.dart';
import 'package:denial_module_engine/shell_preset.dart';
import 'package:denial_module_engine/shell_script_runtime.dart';
import 'package:denial_services/detached_run.dart';
import 'package:denial_services/kit_ipc.dart' show kitIpcSocketPath;
import 'package:denial_services/kit_system_settings.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_preferences.dart';
import '../bar_settings.dart';

void _launchSystemSettings({String? page}) {
  final cmd = kitSystemSettingsCommand(page: page);
  if (cmd.isEmpty) return;
  unawaited(spawnDetachedFireAndForget(cmd.first, cmd.sublist(1)));
}

Directory _pluginsRootDir() =>
    kitStore.file?.parent ?? Directory.systemTemp;

// -----------------------------------------------------------------------------
// Section 6: Launcher & Shortcuts (`launcher`)
// -----------------------------------------------------------------------------

class ShellLauncherShortcutsPage extends StatelessWidget {
  const ShellLauncherShortcutsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    return KitSettingsScrollView(
      children: <Widget>[
        KitSettingsSection(
          title: zh ? '启动器与快捷键' : 'Launcher & Global Shortcuts',
          note: zh
              ? '管理启动器搜索与系统全局快捷键；底层系统快捷键入口可直接跳至系统设置。'
              : 'Configure launcher behavior, context menus, and jump to host keyboard shortcuts.',
          children: <Widget>[
            KitSettingsRow(
              label: zh ? '系统快捷键设置' : 'System Keyboard Shortcuts',
              note: zh
                  ? '打开 Denial 原生系统设置管理合成器级快捷键绑定'
                  : 'Open Denial System Settings for compositor-level keybindings',
              trailing: KitSettingsButton(
                label: zh ? '打开系统设置' : 'Open System Settings',
                icon: Icons.open_in_new_rounded,
                onTap: () => _launchSystemSettings(),
              ),
            ),
          ],
        ),
        KitSettingsAnchor(
          anchorId: 'launcher.bar_menu',
          child: KitContextMenuActionsEditor(
            surface: 'bar',
            title: zh ? '顶栏右键快捷动作' : 'Top Bar Right-Click Actions',
            note: zh
                ? '为顶栏右键菜单追加自定义动作。'
                : 'Append custom quick actions to the Top Bar right-click menu.',
          ),
        ),
        KitContextMenuActionsEditor(
          surface: 'dock',
          title: zh ? '程序坞空白处右键动作' : 'Dock Background Right-Click Actions',
          note: zh
              ? '为程序坞空白处右键菜单追加快捷动作。'
              : 'Append custom actions to the Dock background context menu.',
        ),
        KitContextMenuActionsEditor(
          surface: 'dock_app',
          title: zh ? '程序坞应用图标右键动作' : 'Dock App Right-Click Actions',
          note: zh
              ? '支持 {appId} / {appName} / {launchId} 安全环境变量占位符。'
              : 'Supports {appId}, {appName}, and {launchId} environment placeholders.',
        ),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// Section 8: Profiles & Backup (`profiles`)
// -----------------------------------------------------------------------------

class ShellProfilesBackupPage extends ConsumerStatefulWidget {
  const ShellProfilesBackupPage({super.key});

  @override
  ConsumerState<ShellProfilesBackupPage> createState() =>
      _ShellProfilesBackupPageState();
}

class _ShellProfilesBackupPageState
    extends ConsumerState<ShellProfilesBackupPage> {
  String? _statusMessage;
  String? _pendingImportJson;
  List<KitProfileDiffItem> _pendingDiff = const <KitProfileDiffItem>[];
  String? _pendingPresetId;

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    kitPreset.addListener(_onChanged);
    kitSettingSchema.addListener(_onChanged);
  }

  @override
  void dispose() {
    kitPreset.removeListener(_onChanged);
    kitSettingSchema.removeListener(_onChanged);
    super.dispose();
  }

  String _exportCurrentJson() {
    final barLayout =
        ref.read(barSettingsProvider).value?.layoutJson() ??
        const <String, Object?>{};
    return kitSettingSchema.exportProfileJson(
      activePresetId: kitPreset.value,
      extras: <String, Object?>{
        'bar': barLayout,
      },
    );
  }

  Future<void> _copyProfileToClipboard(bool zh) async {
    final json = _exportCurrentJson();
    await Clipboard.setData(ClipboardData(text: json));
    if (!mounted) return;
    setState(() {
      _statusMessage = zh
          ? '已将完整单文件配置档复制到剪贴板（${json.length} 字符）。'
          : 'Copied single-file profile JSON to clipboard (${json.length} chars).';
    });
  }

  Future<void> _saveProfileToFile(bool zh) async {
    try {
      final dir = Directory('${_pluginsRootDir().path}/profiles');
      if (!dir.existsSync()) dir.createSync(recursive: true);
      final ts = DateTime.now().toIso8601String().replaceAll(':', '-');
      final out = File('${dir.path}/denial-profile-$ts.json');
      await out.writeAsString(_exportCurrentJson());
      if (!mounted) return;
      setState(() {
        _statusMessage = zh ? '已导出到 ${out.path}' : 'Saved profile to ${out.path}';
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => _statusMessage = 'Export failed: $e');
    }
  }

  Future<void> _previewClipboardImport(bool zh) async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final raw = data?.text ?? '';
    final diff = kitSettingSchema.diffProfileJson(raw);
    if (!mounted) return;
    if (diff.error != null) {
      setState(() {
        _pendingImportJson = null;
        _pendingDiff = const <KitProfileDiffItem>[];
        _pendingPresetId = null;
        _statusMessage = zh
            ? '剪贴板不是有效的配置档 JSON：${diff.error}'
            : 'Clipboard is not a valid profile JSON: ${diff.error}';
      });
      return;
    }
    setState(() {
      _pendingImportJson = raw;
      _pendingDiff = diff.changes;
      _pendingPresetId = diff.presetId;
      _statusMessage = zh
          ? '已解析配置档：预设 ${diff.presetId ?? "保持当前"}，将修改 ${diff.changes.length} 项设置。'
          : 'Parsed profile: preset ${diff.presetId ?? "unchanged"}, ${diff.changes.length} setting changes.';
    });
  }

  void _switchProfileWithUndo(ShellPreset preset, bool zh) {
    final prev = ShellPreset.byId(kitPreset.value);
    if (prev.id == preset.id) return;
    applyShellPreset(ref, preset);
    kitSettingsContext.update(activePresetId: preset.id);
    kitSettingsUndo.push(
      KitSettingsUndoAction(
        id: 'preset:${preset.id}',
        label: 'Switched to ${_profileTitle(preset.id, false)}',
        zhLabel: '已切换为 ${_profileTitle(preset.id, true)}',
        undo: () {
          applyShellPreset(ref, prev);
          kitSettingsContext.update(activePresetId: prev.id);
        },
        redo: () {
          applyShellPreset(ref, preset);
          kitSettingsContext.update(activePresetId: preset.id);
        },
      ),
    );
  }

  void _confirmPendingImport(bool zh) {
    final raw = _pendingImportJson;
    if (raw == null) return;
    final prevJson = _exportCurrentJson();
    final res = kitSettingSchema.importProfileJson(
      raw,
      onPreset: (presetId) {
        final target = ShellPreset.byId(presetId);
        applyShellPreset(ref, target);
        kitSettingsContext.update(activePresetId: target.id);
      },
    );
    if (res.ok && res.extras['bar'] is Map) {
      final rawBar = Map<String, Object?>.from(res.extras['bar'] as Map);
      unawaited(
        ref
            .read(barSettingsProvider.notifier)
            .save((cur) => cur.withLayout(rawBar)),
      );
    }
    if (res.ok) {
      kitSettingsUndo.push(
        KitSettingsUndoAction(
          id: 'import_profile',
          label: 'Imported profile (${res.appliedCount} settings)',
          zhLabel: '已导入配置档（${res.appliedCount} 项设置）',
          undo: () {
            kitSettingSchema.importProfileJson(
              prevJson,
              onPreset: (presetId) {
                final prevTarget = ShellPreset.byId(presetId);
                applyShellPreset(ref, prevTarget);
                kitSettingsContext.update(activePresetId: prevTarget.id);
              },
            );
          },
          redo: () {
            kitSettingSchema.importProfileJson(
              raw,
              onPreset: (presetId) {
                final target = ShellPreset.byId(presetId);
                applyShellPreset(ref, target);
                kitSettingsContext.update(activePresetId: target.id);
              },
            );
          },
        ),
      );
    }
    setState(() {
      _pendingImportJson = null;
      _pendingDiff = const <KitProfileDiffItem>[];
      _pendingPresetId = null;
      _statusMessage = res.ok
          ? (zh
                ? '已导入配置档：成功应用 ${res.appliedCount} 项设置（可按 Ctrl+Z 撤销）。'
                : 'Imported profile: applied ${res.appliedCount} settings (Ctrl+Z to undo).')
          : (res.error ?? 'Import failed');
    });
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final p = KitSettingsThemePalette.of(context);
    final accent = p.accent;
    final activeId = kitPreset.value;
    final modified = kitSettingSchema.modifiedEntries;

    return KitSettingsScrollView(
      children: <Widget>[
        KitSettingsSection(
          title: zh ? '官方精选配置档（4 套）' : 'Curated Flagship Profiles',
          note: zh
              ? '基于同一套参数化引擎构建，点击即实时切换，随时可按 Ctrl+Z 一键撤回。'
              : 'Four curated profiles powered by one parameterized engine, instant and Ctrl+Z undoable.',
          children: <Widget>[
            for (final preset in ShellPreset.all)
              KitSettingsRow(
                label: _profileTitle(preset.id, zh),
                note: _profileSubtitle(preset.id, zh),
                trailing: activeId == preset.id
                    ? Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          zh ? '当前使用' : 'Active',
                          style: KitSettingsType.caption(
                            context,
                            color: accent,
                          ).copyWith(fontWeight: FontWeight.w600),
                        ),
                      )
                    : KitSettingsButton(
                        label: zh ? '切换' : 'Apply',
                        primary: preset.id == 'mac',
                        onTap: () => _switchProfileWithUndo(preset, zh),
                      ),
              ),
          ],
        ),
        KitSettingsSection(
          title: zh ? '单文件配置档导入与分享' : 'Single-File Profile Backup & Share',
          note: zh
              ? '将外观、顶栏布局、程序坞与全部 Schema 设置导出为一份可读 JSON，方便 dotfiles 备份或分享。'
              : 'Export or import your entire desktop configuration as one clean JSON file.',
          children: <Widget>[
            KitSettingsRow(
              label: zh ? '导出完整配置档' : 'Export Profile',
              note: zh
                  ? '复制 JSON 到剪贴板，或保存到 ~/.config/denial/plugins/profiles/'
                  : 'Copy JSON to clipboard or save under ~/.config/denial/plugins/profiles/',
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  KitSettingsButton(
                    label: zh ? '复制 JSON' : 'Copy JSON',
                    icon: KitIcons.clipboard,
                    onTap: () => unawaited(_copyProfileToClipboard(zh)),
                  ),
                  const SizedBox(width: 8),
                  KitSettingsButton(
                    label: zh ? '保存文件' : 'Save File',
                    icon: Icons.save_alt_rounded,
                    onTap: () => unawaited(_saveProfileToFile(zh)),
                  ),
                ],
              ),
            ),
            KitSettingsRow(
              label: zh ? '从剪贴板导入配置档' : 'Import Profile from Clipboard',
              note: zh
                  ? '先预览将要修改的项目差异，应用后仍支持 Ctrl+Z 整批撤销'
                  : 'Previews exact setting diffs before applying; Ctrl+Z undoes cleanly',
              trailing: KitSettingsButton(
                label: zh ? '读取并预览差异' : 'Preview Diff',
                icon: Icons.file_download_outlined,
                onTap: () => unawaited(_previewClipboardImport(zh)),
              ),
            ),
            if (_pendingImportJson != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(p.cardRadius),
                    border: Border.all(
                      color: accent.withValues(alpha: 0.28),
                      width: 0.8,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Text(
                        zh
                            ? '待应用变更（预设：${_pendingPresetId ?? "不变"}，共 ${_pendingDiff.length} 项）'
                            : 'Pending changes (preset: ${_pendingPresetId ?? "unchanged"}, ${_pendingDiff.length} items)',
                        style: KitSettingsType.caption(
                          context,
                          color: p.textPrimary,
                        ).copyWith(fontWeight: FontWeight.w600),
                      ),
                      for (final d in _pendingDiff.take(8))
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            '${zh ? d.zhTitle : d.title}: ${d.currentValue} -> ${d.incomingValue}',
                            style: KitSettingsType.caption(
                              context,
                              color: p.textSecondary,
                            ),
                          ),
                        ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: <Widget>[
                          KitSettingsButton(
                            label: zh ? '取消' : 'Cancel',
                            onTap: () => setState(() {
                              _pendingImportJson = null;
                              _pendingDiff = const <KitProfileDiffItem>[];
                            }),
                          ),
                          const SizedBox(width: 8),
                          KitSettingsButton(
                            label: zh ? '确认导入' : 'Apply Profile',
                            primary: true,
                            onTap: () => _confirmPendingImport(zh),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            if (_statusMessage != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 2, 12, 10),
                child: Text(
                  _statusMessage!,
                  style: KitSettingsType.caption(
                    context,
                    color: p.textSecondary,
                  ),
                ),
              ),
          ],
        ),
        if (modified.isEmpty)
          KitSettingsEmptyState(
            icon: Icons.verified_outlined,
            title: zh ? '全部设置均保持出厂默认' : 'All Settings Are at Default',
            subtitle: zh
                ? '你还没有修改任何 Schema 设置；随时调优后这里会列出完整清单并支持单项一键撤销。'
                : 'No customized settings yet. Any adjustments will appear here with instant undoable reset.',
          )
        else
          KitSettingsSection(
            title: zh
                ? '已修改设置总览（${modified.length} 项）'
                : 'Customized Settings (${modified.length})',
            note: zh
                ? '重置不会弹出二次确认框，随时可按 Ctrl+Z 撤销。'
                : 'Resets apply immediately with no modal popups and can be undone via Ctrl+Z.',
            children: <Widget>[
              for (final entry in modified)
                KitSettingsRow(
                  label: entry.displayTitle(chinese: zh),
                  note: '${entry.getValue()} (default: ${entry.defaultValue})',
                  trailing: KitSettingsButton(
                    label: zh ? '恢复' : 'Reset',
                    icon: Icons.restart_alt_rounded,
                    onTap: () => kitSettingSchema.resetEntry(entry.id),
                  ),
                ),
              KitSettingsRow(
                label: zh ? '全部恢复默认' : 'Reset All Settings',
                note: zh
                    ? '立即重置上述 ${modified.length} 项设置（8 秒内可一键撤销）'
                    : 'Immediately restore all ${modified.length} settings (undoable)',
                trailing: KitSettingsButton(
                  label: zh ? '全部重置' : 'Reset All',
                  danger: true,
                  onTap: () => kitSettingSchema.resetAll(),
                ),
              ),
            ],
          ),
      ],
    );
  }

  static String _profileTitle(String id, bool zh) => switch (id) {
    'mac' => zh ? 'macOS 液态玻璃（旗舰默认）' : 'macOS Liquid Glass (Flagship)',
    'capsule' => zh ? '极简悬浮胶囊' : 'Floating Capsule',
    'material' => zh ? '壁纸动态配色（Material）' : 'Dynamic Material',
    'taskbar' => zh ? '紧凑底部任务栏' : 'Compact Taskbar',
    _ => id,
  };

  static String _profileSubtitle(String id, bool zh) => switch (id) {
    'mac' => zh
        ? '液态玻璃顶栏、灵动岛、波浪悬浮程序坞与 macOS 风格控制中心'
        : 'Liquid Glass menu bar, Dynamic Island, floating wave Dock, and macOS Control Center',
    'capsule' => zh
        ? '极简悬浮圆角胶囊顶栏与右侧抽屉面板，清爽克制'
        : 'Minimal floating rounded pill top bar with clean right-edge drawer',
    'material' => zh
        ? '壁纸 HCT 动态取色与宽卡片 Bento 仪表盘'
        : 'Live Wallpaper HCT Material 3 palette with wide Bento dashboard',
    'taskbar' => zh
        ? '底部 48px 紧凑任务栏、开始菜单与折叠托盘方格'
        : 'Compact 48px bottom taskbar, Start menu, and overflow tray grid',
    _ => '',
  };
}

// -----------------------------------------------------------------------------
// Section 9: Advanced (`advanced`)
// -----------------------------------------------------------------------------

class ShellAdvancedPage extends StatefulWidget {
  const ShellAdvancedPage({super.key});

  @override
  State<ShellAdvancedPage> createState() => _ShellAdvancedPageState();
}

class _ShellAdvancedPageState extends State<ShellAdvancedPage> {
  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    shellScriptManager.addListener(_onChanged);
  }

  @override
  void dispose() {
    shellScriptManager.removeListener(_onChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final p = KitSettingsThemePalette.of(context);
    final packs = shellScriptManager.discoveredPacks();
    final qjsProbe = QjsLibraryLocator.locate();
    final scriptsDir = _pluginsRootDir().path;

    return KitSettingsScrollView(
      children: <Widget>[
        if (packs.isEmpty)
          Padding(
            padding: EdgeInsets.only(bottom: p.sectionGap),
            child: KitSettingsEmptyState(
              icon: Icons.code_rounded,
              title: qjsProbe.found
                  ? (zh ? '尚未放置自定义脚本小组件' : 'No Custom Scripts Installed')
                  : (zh ? '脚本引擎动态库尚未安装' : 'QuickJS Script Engine Not Built Yet'),
              subtitle: qjsProbe.found
                  ? (zh
                        ? '将轻量 JS 小组件或数据源放入 $scriptsDir/extensions/ 即可自动热加载。'
                        : 'Drop JS widget or service scripts into $scriptsDir/extensions/ for automatic hot reload.')
                  : (zh
                        ? '仅在使用自定义 JS 脚本包时才需要编译一次 libdenial_qjs.so（不影响原生桌面壳功能）。'
                        : 'Only needed if you run custom JS script packs (native shell works fully without it). Run sh tools/build_qjs.sh once to enable.'),
              primaryLabel: zh ? '打开脚本目录' : 'Open Scripts Folder',
              onPrimaryTap: () => unawaited(
                spawnDetachedFireAndForget('xdg-open', <String>[scriptsDir]),
              ),
              secondaryLabel: qjsProbe.found
                  ? (zh ? '重新扫描' : 'Rescan')
                  : (zh ? '复制编译命令' : 'Copy Build Command'),
              onSecondaryTap: () {
                if (qjsProbe.found) {
                  unawaited(shellScriptManager.reloadAll());
                } else {
                  Clipboard.setData(
                    const ClipboardData(text: 'sh tools/build_qjs.sh'),
                  );
                }
              },
            ),
          )
        else
          KitSettingsSection(
            title: zh ? '自定义脚本小组件目录（高级）' : 'Custom Scripts Folder (Advanced)',
            note: zh
                ? '已加载 ${packs.length} 个脚本包，QuickJS 引擎：${qjsProbe.found ? "就绪" : "未安装动态库"}。'
                : '${packs.length} script pack(s) discovered; QuickJS: ${qjsProbe.found ? "ready" : "library missing"}.',
            children: <Widget>[
              KitSettingsRow(
                label: zh ? '脚本目录与重载' : 'Scripts Directory & Reload',
                note: scriptsDir,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    KitSettingsButton(
                      label: zh ? '重载' : 'Reload',
                      icon: Icons.refresh_rounded,
                      onTap: () => unawaited(shellScriptManager.reloadAll()),
                    ),
                    const SizedBox(width: 8),
                    KitSettingsButton(
                      label: zh ? '打开目录' : 'Open Folder',
                      icon: Icons.folder_open_rounded,
                      onTap: () => unawaited(
                        spawnDetachedFireAndForget('xdg-open', <String>[scriptsDir]),
                      ),
                    ),
                  ],
                ),
              ),
              for (final pack in packs)
                KitSettingsRow(
                  label: zh && pack.zhName.isNotEmpty ? pack.zhName : pack.name,
                  note: '${pack.id} (${pack.mode.name})',
                  trailing: KitSwitch(
                    value: pack.enabled,
                    onChanged: (next) {
                      setScriptPackEnabled(
                        rootDirectory: _pluginsRootDir(),
                        packId: pack.id,
                        enabled: next,
                      );
                      unawaited(shellScriptManager.reloadAll());
                    },
                  ),
                ),
            ],
          ),
        KitSettingsSection(
          title: zh ? '宿主系统设置与插件管理' : 'Host System Settings & Plugins',
          note: zh
              ? '系统级插件编译安装、锁屏 PIN 与指纹录入等特权项统一由 Denial 系统设置负责。'
              : 'Privileged tasks such as native plugin installation, lock PIN, and biometrics open directly in Denial System Settings.',
          children: <Widget>[
            KitSettingsRow(
              label: zh ? '宿主插件管理器' : 'Host Plugin Manager',
              note: zh
                  ? '跳转 denial-settings 管理已安装的 Denial 系统插件'
                  : 'Launch denial-settings to manage installed Denial plugins',
              trailing: KitSettingsButton(
                label: zh ? '打开' : 'Open',
                icon: Icons.open_in_new_rounded,
                onTap: () => _launchSystemSettings(),
              ),
            ),
            KitSettingsRow(
              label: zh ? '安全、锁屏与用户' : 'Security, Lock & Users',
              note: zh
                  ? '指纹录入、锁屏密码与系统账户设置'
                  : 'Biometrics, lock screen PIN, and user accounts',
              trailing: KitSettingsButton(
                label: zh ? '打开' : 'Open',
                icon: Icons.open_in_new_rounded,
                onTap: () => _launchSystemSettings(
                  page: KitSystemSettingsPages.about,
                ),
              ),
            ),
          ],
        ),
        KitSettingsSection(
          title: zh ? '本地 IPC 与诊断信息' : 'Local IPC & Diagnostics',
          note: zh
              ? '供快捷键或外部脚本通过 Unix Socket 控制桌面壳。'
              : 'Control the shell from external scripts or keybindings over Unix domain socket.',
          children: <Widget>[
            KitSettingsRow(
              label: zh ? 'IPC Socket 路径' : 'IPC Socket Path',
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
              label: zh ? '运行状态诊断' : 'Runtime Diagnostics',
              note: zh
                  ? '当前配置档：${kitPreset.value}，显示器：${kitSettingsContext.monitorCount} 块，已自定义：${kitSettingSchema.totalModifiedCount} / ${kitSettingSchema.all.length} 项'
                  : 'Profile: ${kitPreset.value}, monitors: ${kitSettingsContext.monitorCount}, customized: ${kitSettingSchema.totalModifiedCount}/${kitSettingSchema.all.length}',
              trailing: Text(
                'OK',
                style: KitSettingsType.caption(context, color: p.accent),
              ),
            ),
          ],
        ),
        KitProgressiveDrawer(
          title: zh ? '事件自动化钩子' : 'Event Automation Hooks',
          subtitle: zh
              ? '在桌面事件触发时运行自定义 shell 钩子（默认折叠）'
              : 'Run custom shell hooks on desktop lifecycle events',
          icon: Icons.webhook_rounded,
          children: const <Widget>[KitEventHooksEditor()],
        ),
      ],
    );
  }
}
