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
import 'package:denial_design/kit_layer.dart' show showKitDialog;
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_setting_schema.dart';
import 'package:denial_design/kit_settings.dart'
    show closeKitSettings, kitSettingsUndo, openKitSettingsPage;
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_store.dart';
import 'package:denial_design/kit_style.dart'
    show KitStyle, kitOmniLauncherSkin, kitStyle, kitUseBuiltinOmniLauncher;
import 'package:denial_flutter_sdk/models.dart'
    show
        DenialShortcutActionTarget,
        DenialShortcutBinding,
        DenialShortcutPluginActionTarget,
        DenialShortcutSpawnShTarget,
        DenialShortcutSpawnTarget;
import 'package:denial_flutter_sdk/state.dart' show shortcutConfigurationProvider;
import 'package:denial_module_engine/desktop_pack_loader.dart'
    show
        DesktopPackSlotRecipe,
        composeDesktopPackFromRecipe,
        desktopPackRuntime;
import 'package:denial_module_engine/kit_module_runtime.dart'
    show syncKitDeclarativeModules;
import 'package:denial_module_engine/kit_module_schema.dart'
    show KitModHost, KitModSpec, kitModules, shellNativeExtensions;
import 'package:denial_module_engine/kit_options_ui.dart';
import 'package:denial_module_engine/kit_presets.dart';
import 'package:denial_module_engine/shell_native_ui_extensions.dart'
    show ShellNativeSettingsSections;
import 'package:denial_module_engine/shell_preset.dart';
import 'package:denial_module_engine/shell_script_runtime.dart';
import 'package:denial_services/detached_run.dart';
import 'package:denial_services/kit_ipc.dart' show kitIpcSocketPath;
import 'package:denial_services/kit_system_settings.dart';
import 'package:denial_services/shell_action_envelope.dart'
    show ShellActionEnvelope, shellActions;
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../bar_preferences.dart';
import '../bar_settings.dart';
import 'desktop_packs_manager_card.dart';
import '../launcher/omni_launcher_models.dart'
    show
        OmniLauncherMode,
        OmniLauncherSkin,
        resolveOmniLauncherSkin,
        shellOmniFrecency;
import '../surface/cc_layout_store.dart';
import 'launchpad_settings_section.dart';
import 'shell_plugin_shortcuts_section.dart';
import 'spotlight_settings_section.dart';

void _launchSystemSettings({String? page}) {
  final cmd = kitSystemSettingsCommand(page: page);
  if (cmd.isEmpty) return;
  unawaited(spawnDetachedFireAndForget(cmd.first, cmd.sublist(1)));
}

Directory _pluginsRootDir() =>
    kitStore.file?.parent ?? Directory.systemTemp;

/// Human name of a curated preset; user presets keep their own label.
String _profileTitle(String id, bool zh) => switch (id) {
  'mac' => zh ? 'macOS 液态玻璃（旗舰默认）' : 'macOS Liquid Glass (Flagship)',
  'taskbar' => zh ? 'Windows 11 任务栏' : 'Windows 11 Taskbar',
  'gnome' => zh ? 'GNOME Adwaita 桌面' : 'GNOME Adwaita',
  'plasma' => zh ? 'KDE Plasma Breeze' : 'KDE Plasma Breeze',
  'cosmic' => zh ? 'COSMIC 桌面' : 'COSMIC Desktop',
  'omarchy' => zh ? 'Omarchy 极简平铺' : 'Omarchy Tiling',
  'capsule' => zh ? '极简悬浮胶囊' : 'Floating Capsule',
  'material' => zh ? '壁纸动态配色（Material）' : 'Dynamic Material',
  _ => ShellPreset.byId(id).label,
};

String _activeShellDisplayName(bool zh) =>
    desktopPackRuntime.activeDisplayName(zh: zh) ??
    _profileTitle(kitPreset.value, zh);

// -----------------------------------------------------------------------------
// Section 6: Launcher & Shortcuts (`launcher`)
// -----------------------------------------------------------------------------

class ShellLauncherShortcutsPage extends ConsumerStatefulWidget {
  const ShellLauncherShortcutsPage({super.key});

  @override
  ConsumerState<ShellLauncherShortcutsPage> createState() =>
      _ShellLauncherShortcutsPageState();
}

class _ShellLauncherShortcutsPageState
    extends ConsumerState<ShellLauncherShortcutsPage> {
  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    kitUseBuiltinOmniLauncher.addListener(_changed);
    kitOmniLauncherSkin.addListener(_changed);
    kitPreset.addListener(_changed);
    kitStyle.addListener(_changed);
    desktopPackRuntime.addListener(_changed);
  }

  @override
  void dispose() {
    kitUseBuiltinOmniLauncher.removeListener(_changed);
    kitOmniLauncherSkin.removeListener(_changed);
    kitPreset.removeListener(_changed);
    kitStyle.removeListener(_changed);
    desktopPackRuntime.removeListener(_changed);
    super.dispose();
  }

  void _openLauncherNow() {
    closeKitSettings();
    unawaited(
      shellActions.dispatch(const ShellActionEnvelope(id: 'omni_launcher.open')),
    );
  }

  void _clearHistory() {
    final had = shellOmniFrecency.entryCount;
    if (had == 0) return;
    final snapshot = shellOmniFrecency.clearAll();
    setState(() {});
    kitSettingsUndo.push(
      KitSettingsUndoAction(
        id: 'omni.clear_history',
        label: 'Cleared launcher usage history',
        zhLabel: '已清空启动器使用记录',
        undo: () {
          shellOmniFrecency.restore(snapshot);
          if (mounted) setState(() {});
        },
        redo: () {
          shellOmniFrecency.clearAll();
          if (mounted) setState(() {});
        },
      ),
    );
  }

  static String _describeShortcutTarget(
    DenialShortcutBinding binding, {
    required bool zh,
  }) {
    final target = binding.target;
    return switch (target) {
      DenialShortcutActionTarget(:final action) => _humanizeShortcutAction(
        action.name,
        zh: zh,
      ),
      DenialShortcutPluginActionTarget(:final id, :final descriptor) =>
        descriptor?.label ?? id,
      DenialShortcutSpawnTarget(:final command, :final desktopFileId) =>
        desktopFileId ?? command.join(' '),
      DenialShortcutSpawnShTarget(:final command) => command,
    };
  }

  static const Map<String, String> _shortcutActionZh = <String, String>{
    'shutdown': '关机',
    'openApplications': '打开应用列表',
    'openDashboard': '打开仪表盘',
    'openOverview': '打开窗口总览',
    'toggleVerticalMaximize': '纵向最大化',
    'resizeGrowWidth': '加宽窗口',
    'resizeShrinkWidth': '收窄窗口',
    'resizeGrowHeight': '增高窗口',
    'resizeShrinkHeight': '降低窗口',
    'resetWindowHeight': '重置窗口高度',
    'resetWindowWidth': '重置窗口宽度',
    'cyclePresetWindowWidth': '循环窗口宽度预设',
    'windowSwitcher': '窗口切换器',
    'openClipboard': '打开剪贴板历史',
    'captureRegion': '区域截图',
    'closeWindow': '关闭窗口',
    'minimizeWindow': '最小化窗口',
    'minimizeAllWindows': '最小化全部窗口',
    'toggleMaximize': '切换最大化',
    'toggleFullscreen': '切换全屏',
    'toggleWindowAlwaysOnTop': '窗口置顶',
    'releasePointer': '释放指针捕获',
    'lockScreen': '锁定屏幕',
    'volumeUp': '音量加',
    'volumeDown': '音量减',
    'volumeMute': '静音',
    'brightnessUp': '亮度加',
    'brightnessDown': '亮度减',
    'nextKeyboardLayout': '下一个键盘布局',
    'previousKeyboardLayout': '上一个键盘布局',
    'openSettings': '打开设置',
    'focusLeft': '聚焦左侧窗口',
    'focusRight': '聚焦右侧窗口',
    'focusUp': '聚焦上方窗口',
    'focusDown': '聚焦下方窗口',
    'swapLeft': '与左侧窗口交换',
    'swapRight': '与右侧窗口交换',
    'swapUp': '与上方窗口交换',
    'swapDown': '与下方窗口交换',
    'previousWorkspace': '上一个工作区',
    'nextWorkspace': '下一个工作区',
    'moveToPreviousWorkspace': '移动到上一个工作区',
    'moveToNextWorkspace': '移动到下一个工作区',
  };

  static String _humanizeShortcutAction(String raw, {required bool zh}) {
    final mapped = _shortcutActionZh[raw];
    if (mapped != null) return mapped;
    if (raw.startsWith('switchWorkspace')) {
      final n = raw.substring('switchWorkspace'.length);
      return zh ? '切换到工作区 $n' : 'Switch to Workspace $n';
    }
    if (raw.startsWith('moveToWorkspace')) {
      final n = raw.substring('moveToWorkspace'.length);
      return zh ? '移动到工作区 $n' : 'Move to Workspace $n';
    }
    final out = StringBuffer();
    for (var i = 0; i < raw.length; i++) {
      final ch = raw[i];
      final upper = ch.toUpperCase();
      if (i > 0 && ch == upper && ch != ch.toLowerCase()) {
        out.write(' ');
      }
      out.write(i == 0 ? upper : ch);
    }
    return out.toString();
  }

  static String _skinLabel(OmniLauncherSkin skin, bool zh) => switch (skin) {
    OmniLauncherSkin.spotlight => zh ? '聚焦搜索' : 'Spotlight',
    OmniLauncherSkin.fluent => zh ? 'Windows Fluent' : 'Fluent',
    OmniLauncherSkin.terminal => zh ? 'Omarchy 终端风' : 'Terminal',
    OmniLauncherSkin.bento => zh ? '便当卡片' : 'Bento',
    OmniLauncherSkin.grid => zh ? '网格图标' : 'Grid',
  };

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final p = KitSettingsThemePalette.of(context);
    final bindings =
        ref
            .watch(shortcutConfigurationProvider)
            .configuration
            ?.shortcuts ??
        const <DenialShortcutBinding>[];
    final builtin = kitUseBuiltinOmniLauncher.value;
    final activeStyle = KitStyle.of(context);
    final autoSkin = resolveOmniLauncherSkin(
      configuredSkin: 'auto',
      chromeLauncherSkin: activeStyle.chrome.launcherSkin,
      archetypeName: activeStyle.archetype.name,
      presetId: kitPreset.value,
    );
    final configuredSkin = kitOmniLauncherSkin.value;
    final effectiveSkin = resolveOmniLauncherSkin(
      configuredSkin: configuredSkin,
      chromeLauncherSkin: activeStyle.chrome.launcherSkin,
      archetypeName: activeStyle.archetype.name,
      presetId: kitPreset.value,
    );
    final activeShellLabel = _activeShellDisplayName(zh);
    final usageCount = shellOmniFrecency.entryCount;

    return KitSettingsScrollView(
      children: <Widget>[
        const ShellNativeSettingsSections(hubId: 'launcher'),
        KitSettingsSection(
          title: zh ? '内置全能启动器' : 'Built-in Omni Launcher',
          note: zh
              ? '同一个启动器覆盖应用、文件、剪贴板历史、数学换算、壁纸、设置跳转与动作；关闭后回退到外部启动器。'
              : 'One launcher covers apps, files, clipboard history, math, wallpapers, settings jumps, and actions. Disable to fall back to the host launcher.',
          children: <Widget>[
            KitSettingsAnchor(
              anchorId: 'launcher.use_builtin',
              child: KitSettingsToggle(
                label: zh ? '使用内置全能启动器' : 'Use Built-in Omni Launcher',
                note: zh
                    ? '桌面搜索、快捷键与程序坞触发优先打开它。'
                    : 'Desktop search, keybindings, and Dock triggers open it first.',
                value: builtin,
                onReset: !builtin
                    ? () => kitUseBuiltinOmniLauncher.value = true
                    : null,
                onChanged: (v) => kitUseBuiltinOmniLauncher.value = v,
              ),
            ),
            KitSettingsAnchor(
              anchorId: 'launcher.skin',
              child: KitSettingsSegmentedRow<String>(
                label: zh ? '启动器皮肤' : 'Launcher Skin',
                note: configuredSkin == 'auto'
                    ? (zh
                          ? '自动：当前桌面「$activeShellLabel」匹配 ${_skinLabel(autoSkin, zh)}。'
                          : 'Auto: active desktop "$activeShellLabel" resolves to ${_skinLabel(autoSkin, zh)}.')
                    : (zh
                          ? '已固定为 ${_skinLabel(effectiveSkin, zh)}，不随桌面风格变化。'
                          : 'Pinned to ${_skinLabel(effectiveSkin, zh)} regardless of desktop style.'),
                enabled: builtin,
                value: configuredSkin,
                onReset: configuredSkin != 'auto'
                    ? () => kitOmniLauncherSkin.value = 'auto'
                    : null,
                options: <KitSegmentOption<String>>[
                  KitSegmentOption<String>(value: 'auto', label: zh ? '自动' : 'Auto'),
                  const KitSegmentOption<String>(
                    value: 'spotlight',
                    label: 'Spotlight',
                  ),
                  const KitSegmentOption<String>(
                    value: 'fluent',
                    label: 'Fluent',
                  ),
                  KitSegmentOption<String>(
                    value: 'terminal',
                    label: zh ? '终端' : 'Terminal',
                  ),
                  const KitSegmentOption<String>(value: 'bento', label: 'Bento'),
                  const KitSegmentOption<String>(value: 'grid', label: 'Grid'),
                ],
                onChanged: (skin) => kitOmniLauncherSkin.value = skin,
              ),
            ),
            KitSettingsRow(
              label: zh ? '打开启动器' : 'Open Launcher Now',
              note: zh
                  ? '关闭设置窗并立即唤起启动器，检查当前皮肤与排序效果。'
                  : 'Close Settings and open the launcher to check the live skin and ranking.',
              trailing: KitSettingsButton(
                label: zh ? '立即打开' : 'Open',
                icon: Icons.open_in_new_rounded,
                primary: true,
                onTap: builtin ? _openLauncherNow : null,
              ),
            ),
            KitSettingsRow(
              label: zh ? '使用记录（频率排序）' : 'Usage History (Frecency)',
              note: zh
                  ? '已记住 $usageCount 个条目的启动频率；清空后按默认顺序排列。'
                  : '$usageCount entries remembered for ranking. Clearing restores default order.',
              trailing: KitSettingsButton(
                label: zh ? '清空记录' : 'Clear History',
                icon: Icons.delete_sweep_outlined,
                onTap: usageCount == 0 ? null : _clearHistory,
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                14,
                6,
                14,
                p.rowVerticalPadding,
              ),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <Widget>[
                  for (final mode in OmniLauncherMode.values)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: p.cardElevatedBg,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: p.hairline, width: 0.75),
                      ),
                      child: Text(
                        mode.label(zh: zh),
                        style: KitSettingsType.caption(
                          context,
                          color: p.textSecondary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
        if (builtin) const SpotlightSettingsSection(),
        const LaunchpadSettingsSection(),
        const ShellPluginShortcutsSection(
          describeTarget: _describeShortcutTarget,
        ),
        KitSettingsSection(
          title: zh ? '系统快捷键速览' : 'System Shortcuts Overview',
          note: zh
              ? '窗口与工作区等合成器级快捷键由 Denial 系统设置统一管理；下方为当前已生效的绑定速览。'
              : 'Compositor window and workspace bindings live in Denial System Settings; below is the live overview.',
          trailing: KitSettingsButton(
            label: zh ? '管理' : 'Manage',
            icon: Icons.open_in_new_rounded,
            onTap: () => _launchSystemSettings(),
          ),
          children: <Widget>[
            if (bindings.isEmpty)
              KitSettingsRow(
                label: zh ? '尚未配置快捷键' : 'No shortcuts configured',
                note: zh
                    ? '前往系统设置添加合成器级快捷键绑定。'
                    : 'Open System Settings to add compositor-level bindings.',
                trailing: KitSettingsButton(
                  label: zh ? '打开系统设置' : 'Open System Settings',
                  onTap: () => _launchSystemSettings(),
                ),
              )
            else
              for (final binding in bindings.take(12))
                KitSettingsRow(
                  label: _describeShortcutTarget(binding, zh: zh),
                  trailing: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: p.cardElevatedBg,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: p.hairline, width: 0.75),
                    ),
                    child: Text(
                      binding.shortcut,
                      style: KitSettingsType.caption(
                        context,
                        color: p.textPrimary,
                      ).copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
            if (bindings.length > 12)
              KitSettingsRow(
                label: zh
                    ? '另有 ${bindings.length - 12} 个快捷键'
                    : '${bindings.length - 12} more shortcuts',
                trailing: KitSettingsButton(
                  label: zh ? '查看全部' : 'View All',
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
  String _tab = 'packs';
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
    desktopPackRuntime.addListener(_onChanged);
  }

  @override
  void dispose() {
    kitPreset.removeListener(_onChanged);
    kitSettingSchema.removeListener(_onChanged);
    desktopPackRuntime.removeListener(_onChanged);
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

  void _deleteUserPreset(ShellPreset preset, bool zh) {
    final wasActive = kitPreset.value == preset.id;
    kitPresets.remove(preset.id);
    if (wasActive) {
      final fallback = ShellPreset.mac;
      applyShellPreset(ref, fallback);
      kitSettingsContext.update(activePresetId: fallback.id);
    }
    setState(() {
      _statusMessage = zh
          ? '已删除配置档「${preset.label}」。'
          : 'Deleted profile "${preset.label}".';
    });
  }

  void _showSaveStyleDialog(bool zh) {
    showKitDialog(
      ref: ref,
      width: 340,
      keyName: 'denial_topbar.save_style',
      debugLabel: 'Save style',
      builder: (context, close) => _SaveStyleSheet(
        zh: zh,
        onCancel: close,
        onSave: (label) {
          final settings =
              ref.read(barSettingsProvider).value ?? BarSettings.defaults;
          final snap = snapshotShellPreset(
            settings,
            id: 'custom_${label.trim().toLowerCase()}',
            label: label,
          );
          final rootDir =
              desktopPackRuntime.rootDirectory ??
              kitStore.file?.parent ??
              Directory.systemTemp;
          final pack = composeDesktopPackFromRecipe(
            rootDirectory: rootDir,
            recipe: DesktopPackSlotRecipe.fromBuiltinPreset(
              snap,
              name: label,
              zhName: label,
            ),
          );
          desktopPackRuntime.scanAndRegister(rootDir, restoreActive: false);
          final registered = desktopPackRuntime.byId(pack.id) ?? pack;
          desktopPackRuntime.activate(registered, persist: true);
          close();
          setState(() {
            _statusMessage = zh
                ? '已保存并切换到桌面风格「${registered.zhName}」。'
                : 'Saved and switched to style "${registered.name}".';
          });
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final p = KitSettingsThemePalette.of(context);
    final accent = p.accent;
    final activeId = desktopPackRuntime.activePackId == null
        ? kitPreset.value
        : '';
    final modified = kitSettingSchema.modifiedEntries;
    final userPresets = kitPresets.value;
    final activeTab = _tab == 'backup' ? 'backup' : 'packs';

    return KitSettingsScrollView(
      children: <Widget>[
        KitSettingsPageTabs(
          activeId: activeTab,
          onSelected: (next) => setState(() => _tab = next),
          tabs: <KitSettingsPageTab>[
            KitSettingsPageTab(
              id: 'packs',
              label: zh ? '风格目录与混搭' : 'Styles & Slot Mix',
              icon: Icons.extension_outlined,
            ),
            KitSettingsPageTab(
              id: 'backup',
              label: zh ? '备份与恢复' : 'Backup & Reset',
              icon: Icons.save_alt_rounded,
            ),
          ],
        ),
        if (activeTab == 'packs') ...<Widget>[
          const ShellNativeSettingsSections(hubId: 'profiles'),
          const DesktopPacksManagerCard(),
        ] else ...<Widget>[
        KitSettingsSection(
          title: zh ? '我的配置档' : 'My Profiles',
          note: zh
              ? '把当前桌面保存成自己的风格，随时切回；也可单独删除。'
              : 'Save the current desktop as your own style, switch back any time, or delete it.',
          trailing: KitSettingsButton(
            label: zh ? '保存当前风格' : 'Save Current Style',
            icon: Icons.bookmark_add_outlined,
            primary: true,
            onTap: () => _showSaveStyleDialog(zh),
          ),
          children: <Widget>[
            if (userPresets.isEmpty)
              KitSettingsRow(
                label: zh ? '还没有保存的风格' : 'No saved styles yet',
                note: zh
                    ? '调好顶栏、程序坞与外观后，点击右上角保存。'
                    : 'Tune the bar, dock, and look, then save from the top right.',
                trailing: const SizedBox.shrink(),
              )
            else
              for (final preset in userPresets)
                KitSettingsRow(
                  label: preset.label,
                  note: zh
                      ? '外观：${preset.look}，顶栏：${preset.barMode}'
                      : 'Look: ${preset.look}, bar: ${preset.barMode}',
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (activeId == preset.id)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Container(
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
                          ),
                        )
                      else
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: KitSettingsButton(
                            label: zh ? '切换' : 'Apply',
                            onTap: () => _switchProfileWithUndo(preset, zh),
                          ),
                        ),
                      KitSettingsButton(
                        label: zh ? '删除' : 'Delete',
                        icon: Icons.delete_outline_rounded,
                        danger: true,
                        onTap: () => _deleteUserPreset(preset, zh),
                      ),
                    ],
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
      ],
    );
  }
}

/// Small naming sheet for saving the current desktop as a user profile.
class _SaveStyleSheet extends StatefulWidget {
  const _SaveStyleSheet({
    required this.zh,
    required this.onSave,
    required this.onCancel,
  });

  final bool zh;
  final ValueChanged<String> onSave;
  final VoidCallback onCancel;

  @override
  State<_SaveStyleSheet> createState() => _SaveStyleSheetState();
}

class _SaveStyleSheetState extends State<_SaveStyleSheet> {
  late final TextEditingController _name = TextEditingController(
    text: widget.zh ? '我的风格' : 'My Style',
  );

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    final label = _name.text.trim().isEmpty
        ? (widget.zh ? '我的风格' : 'My Style')
        : _name.text.trim();
    widget.onSave(label);
  }

  @override
  Widget build(BuildContext context) {
    final zh = widget.zh;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            zh ? '保存当前风格' : 'Save Current Style',
            style: KitSettingsType.pageTitle(context).copyWith(fontSize: 15),
          ),
          const SizedBox(height: 4),
          Text(
            zh
                ? '把当前顶栏、程序坞、外观与预设快照保存为一份可随时切回的配置档。'
                : 'Snapshot the current bar, dock, look, and preset into a profile you can switch back to.',
            style: KitSettingsType.caption(context),
          ),
          const SizedBox(height: 12),
          KitTextField(
            controller: _name,
            autofocus: true,
            hintText: zh ? '配置档名称' : 'Profile name',
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: <Widget>[
              KitSettingsButton(
                label: zh ? '取消' : 'Cancel',
                onTap: widget.onCancel,
              ),
              const SizedBox(width: 8),
              KitSettingsButton(
                label: zh ? '保存' : 'Save',
                primary: true,
                onTap: _submit,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Section 9: Advanced (`advanced`)
// -----------------------------------------------------------------------------

class ShellAdvancedPage extends ConsumerStatefulWidget {
  const ShellAdvancedPage({super.key});

  @override
  ConsumerState<ShellAdvancedPage> createState() => _ShellAdvancedPageState();
}

class _ShellAdvancedPageState extends ConsumerState<ShellAdvancedPage> {
  String _tab = 'scripts';

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    shellScriptManager.addListener(_onChanged);
    desktopPackRuntime.addListener(_onChanged);
    kitModules.addListener(_onChanged);
    shellNativeExtensions.addListener(_onChanged);
  }

  @override
  void dispose() {
    shellScriptManager.removeListener(_onChanged);
    desktopPackRuntime.removeListener(_onChanged);
    kitModules.removeListener(_onChanged);
    shellNativeExtensions.removeListener(_onChanged);
    super.dispose();
  }

  void _deleteModule(KitModSpec spec) {
    final notifier = ref.read(barSettingsProvider.notifier);
    final cfg = resolveActiveCcLayoutConfig();
    kitModules.remove(spec.id);
    syncKitDeclarativeModules();
    if (spec.hosts.contains(KitModHost.controlCenter)) {
      unawaited(notifier.save((s) => removeCcTile(s, cfg, spec.id)));
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final p = KitSettingsThemePalette.of(context);
    final packs = shellScriptManager.discoveredPacks();
    final qjsProbe = QjsLibraryLocator.locate();
    final scriptsDir = _pluginsRootDir().path;
    final modules = <KitModSpec>[
      for (final spec in kitModules.all)
        if (!spec.id.startsWith('blueprint.')) spec,
    ];
    final extensions = shellNativeExtensions.extensions;
    final shaderSlots = shellNativeExtensions.shaderAssets;

    return KitSettingsScrollView(
      children: <Widget>[
        KitSettingsPageTabs(
          activeId: _tab,
          onSelected: (next) => setState(() => _tab = next),
          tabs: <KitSettingsPageTab>[
            KitSettingsPageTab(
              id: 'scripts',
              label: zh ? '脚本与扩展' : 'Scripts & Modules',
              icon: Icons.code_rounded,
            ),
            KitSettingsPageTab(
              id: 'ipc',
              label: zh ? '系统与 IPC' : 'System & IPC',
              icon: Icons.terminal_rounded,
            ),
            KitSettingsPageTab(
              id: 'hooks',
              label: zh ? '事件钩子' : 'Event Hooks',
              icon: Icons.webhook_rounded,
            ),
          ],
        ),
        if (_tab == 'scripts') ...<Widget>[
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
              onPrimaryTap: () {
                try {
                  Directory(scriptsDir).createSync(recursive: true);
                } on Object {
                  // Best-effort folder creation before opening.
                }
                unawaited(
                  spawnDetachedFireAndForget('xdg-open', <String>[scriptsDir]),
                );
              },
              secondaryLabel: qjsProbe.found
                  ? (zh ? '重新扫描' : 'Rescan')
                  : (zh ? '复制编译命令' : 'Copy Build Command'),
              onSecondaryTap: () {
                if (qjsProbe.found) {
                  unawaited(shellScriptManager.reloadAll());
                } else {
                  Clipboard.setData(
                    const ClipboardData(
                      text:
                          'git clone https://github.com/FFT-infra/denial-shell-plugins.git && cd denial-shell-plugins && sh tools/build_qjs.sh',
                    ),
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
                      onTap: () {
                        try {
                          Directory(scriptsDir).createSync(recursive: true);
                        } on Object {
                          // Best-effort folder creation before opening.
                        }
                        unawaited(
                          spawnDetachedFireAndForget('xdg-open', <String>[
                            scriptsDir,
                          ]),
                        );
                      },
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
          title: zh ? '自定义磁贴与小组件' : 'Custom Tiles & Widgets',
          note: zh
              ? '所有自定义磁贴与小组件都是声明式模块；删除后立即从桌面壳卸载。'
              : 'Every custom tile and widget is a declarative module; deleting one unloads it from the shell immediately.',
          trailing: KitSettingsButton(
            label: zh ? '新建磁贴' : 'New Tile',
            icon: Icons.add_rounded,
            onTap: () => openKitSettingsPage('control_center', tab: 'tiles'),
          ),
          children: <Widget>[
            if (modules.isEmpty)
              KitSettingsRow(
                label: zh ? '还没有自定义模块' : 'No custom modules yet',
                note: zh
                    ? '在控制中心页新建自定义磁贴，或放入脚本包。'
                    : 'Create a custom tile on the Control Center page, or install a script pack.',
                trailing: const SizedBox.shrink(),
              )
            else
              for (final spec in modules)
                KitSettingsRow(
                  label: spec.name,
                  note:
                      '${spec.id}  /  ${spec.hosts.map((h) => zh ? h.zhLabel : h.label).join(', ')}  /  ${spec.tileSize.gridLabel}',
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (spec.hosts.contains(KitModHost.controlCenter))
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: KitSettingsButton(
                            label: zh ? '在磁贴页编辑' : 'Edit Tile',
                            icon: Icons.edit_outlined,
                            onTap: () => openKitSettingsPage(
                              'control_center',
                              tab: 'tiles',
                            ),
                          ),
                        ),
                      KitSettingsButton(
                        label: zh ? '删除' : 'Delete',
                        icon: Icons.delete_outline_rounded,
                        danger: true,
                        onTap: () => _deleteModule(spec),
                      ),
                    ],
                  ),
                ),
          ],
        ),
        KitSettingsSection(
          title: zh ? '原生扩展与着色器' : 'Native Extensions & Shaders',
          note: zh
              ? '编译期 Dart 扩展可注册原生小组件、磁贴、预设与 .frag 着色器槽位；此处为当前已加载清单。'
              : 'Compile-time Dart extensions can register native widgets, tiles, presets, and .frag shader slots. This is the loaded inventory.',
          children: <Widget>[
            if (extensions.isEmpty && shaderSlots.isEmpty)
              KitSettingsRow(
                label: zh ? '未加载原生扩展' : 'No native extensions loaded',
                note: zh
                    ? '编写独立的 Denial @Plugin() 插件（@Provides(ShellNativeExtension)）并通过 denial-plugins add 安装后，即可在此看到。'
                    : 'Install a standalone Denial @Plugin() providing ShellNativeExtension via denial-plugins add to see it here.',
                trailing: const SizedBox.shrink(),
              )
            else ...<Widget>[
              for (final ext in extensions)
                KitSettingsRow(
                  label: ext.name,
                  note:
                      '${ext.id}  /  v${ext.version}  /  ${zh ? "优先级" : "priority"} ${ext.priority}',
                  trailing: Text(
                    '${ext.shaderAssets.length} ${zh ? "着色器" : "shaders"}',
                    style: KitSettingsType.caption(context),
                  ),
                ),
              if (shaderSlots.isNotEmpty)
                KitSettingsRow(
                  label: zh ? '着色器槽位' : 'Shader Slots',
                  note: shaderSlots.keys.join(', '),
                  trailing: Text(
                    '${shaderSlots.length}',
                    style: KitSettingsType.caption(context),
                  ),
                ),
            ],
          ],
        ),
        const ShellNativeSettingsSections(hubId: 'advanced'),
        ],
        if (_tab == 'ipc') ...<Widget>[
        _buildHostSystemSettingsSection(context, zh),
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
                  ? '当前桌面：${desktopPackRuntime.activePackId ?? kitPreset.value}，显示器：${kitSettingsContext.monitorCount} 块，已自定义：${kitSettingSchema.totalModifiedCount} / ${kitSettingSchema.all.length} 项'
                  : 'Active shell: ${desktopPackRuntime.activePackId ?? kitPreset.value}, monitors: ${kitSettingsContext.monitorCount}, customized: ${kitSettingSchema.totalModifiedCount}/${kitSettingSchema.all.length}',
              trailing: Text(
                'OK',
                style: KitSettingsType.caption(context, color: p.accent),
              ),
            ),
          ],
        ),
        ],
        if (_tab == 'hooks')
          const KitSettingsAnchor(
            anchorId: 'advanced.hooks',
            child: KitEventHooksEditor(),
          ),
      ],
    );
  }

  Widget _buildHostSystemSettingsSection(BuildContext context, bool zh) {
    return KitSettingsSection(
      title: zh ? '宿主系统设置与插件管理' : 'Host System Settings & Plugins',
      note: zh
          ? '插件编译安装、锁屏 PIN、指纹与账户等特权项统一由 Denial 系统设置负责。'
          : 'Privileged tasks such as plugin installation, lock PIN, biometrics, and accounts live in Denial System Settings.',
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
          label: zh ? '显示与显示器' : 'Displays',
          note: zh
              ? '分辨率、缩放与多显示器排布'
              : 'Resolution, scaling, and multi-monitor layout',
          trailing: KitSettingsButton(
            label: zh ? '打开' : 'Open',
            icon: Icons.open_in_new_rounded,
            onTap: () =>
                _launchSystemSettings(page: KitSystemSettingsPages.displays),
          ),
        ),
        KitSettingsRow(
          label: zh ? '声音与音频设备' : 'Sound & Audio Devices',
          note: zh
              ? '输出设备、音量与麦克风'
              : 'Output devices, volume, and microphone',
          trailing: KitSettingsButton(
            label: zh ? '打开' : 'Open',
            icon: Icons.open_in_new_rounded,
            onTap: () =>
                _launchSystemSettings(page: KitSystemSettingsPages.sound),
          ),
        ),
        KitSettingsRow(
          label: zh ? '电源、锁屏与休眠' : 'Power, Lock & Sleep',
          note: zh
              ? '休眠策略、锁屏超时与电源按钮行为'
              : 'Sleep policy, lock timeout, and power button behavior',
          trailing: KitSettingsButton(
            label: zh ? '打开' : 'Open',
            icon: Icons.open_in_new_rounded,
            onTap: () =>
                _launchSystemSettings(page: KitSystemSettingsPages.power),
          ),
        ),
        KitSettingsRow(
          label: zh ? '关于本机' : 'About This System',
          note: zh
              ? '系统版本、硬件与构建信息'
              : 'OS version, hardware, and build details',
          trailing: KitSettingsButton(
            label: zh ? '打开' : 'Open',
            icon: Icons.open_in_new_rounded,
            onTap: () =>
                _launchSystemSettings(page: KitSystemSettingsPages.about),
          ),
        ),
      ],
    );
  }
}
