import 'dart:async';
import 'dart:io';

import 'package:denial_design/kit_controls.dart' show KitSwitch;
import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_store.dart' show kitStore;
import 'package:denial_design/kit_style.dart';
import 'package:denial_module_engine/desktop_pack_loader.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show shellManifestRegistry, shellNativeExtensions;
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:denial_module_engine/shell_preset.dart';
import 'package:denial_services/detached_run.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons;

import '../surface/shell_window_frame_sync.dart'
    show kitGtkWindowControlsSync, setKitGtkWindowControlsSync;
import 'window_app_rules_card.dart';

/// Manages installed native `@Plugin()` desktop packs (`shellNativeExtensions`)
/// alongside user pure-JSON directory packs (`desktopPackRuntime`: clone,
/// rescan, activate/deactivate, delete, and slot mix & match) with zero script
/// runtime overhead.
class InstalledDesktopPacksCard extends StatefulWidget {
  const InstalledDesktopPacksCard({super.key});

  @override
  State<InstalledDesktopPacksCard> createState() =>
      _InstalledDesktopPacksCardState();
}

class _InstalledDesktopPacksCardState extends State<InstalledDesktopPacksCard> {
  String? _status;

  Directory get _rootDir => kitStore.file?.parent ?? Directory.systemTemp;

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    shellNativeExtensions.addListener(_changed);
    shellManifestRegistry.addListener(_changed);
    desktopSlotOverrides.addListener(_changed);
    desktopPackRuntime.addListener(_changed);
    kitPreset.addListener(_changed);
    ShellPreset.addBuiltinChangedListener(_onPresetChanged);
  }

  @override
  void dispose() {
    shellNativeExtensions.removeListener(_changed);
    shellManifestRegistry.removeListener(_changed);
    desktopSlotOverrides.removeListener(_changed);
    desktopPackRuntime.removeListener(_changed);
    kitPreset.removeListener(_changed);
    ShellPreset.removeBuiltinChangedListener(_onPresetChanged);
    super.dispose();
  }

  void _onPresetChanged(String _) => _changed();

  void _copy(String text, bool zh) {
    Clipboard.setData(ClipboardData(text: text));
    setState(() {
      _status = zh ? '已复制命令：$text' : 'Copied command: $text';
    });
  }

  void _activatePack(DesktopPackBundle pack, bool zh) {
    desktopPackRuntime.activate(pack, persist: true, playStartupSound: true);
    setState(() {
      _status = zh
          ? '已激活风格「${pack.zhName}」'
          : 'Activated style "${pack.name}"';
    });
  }

  void _deactivatePack(bool zh) {
    desktopPackRuntime.deactivate(persist: true, clearManifestOverride: true);
    final preset = ShellPreset.byId(kitPreset.value);
    setState(() {
      _status = zh
          ? '已切回预设「${preset.zhLabel ?? preset.label}」'
          : 'Restored preset "${preset.label}"';
    });
  }

  void _cloneActivePreset(bool zh) {
    final preset = ShellPreset.byId(kitPreset.value);
    final manifest = shellManifestRegistry.resolveActive(preset.id);
    if (manifest == null) return;
    final cloned = clonePresetToDesktopPack(
      rootDirectory: _rootDir,
      manifest: manifest,
      look: kitStyle.value.look,
    );
    desktopPackRuntime.scanAndRegister(_rootDir, restoreActive: false);
    setState(() {
      _status = zh
          ? '已克隆到 ${cloned.directoryPath}（pack.json、look.json、window_frame.json、manifest.json）'
          : 'Cloned to ${cloned.directoryPath} (pack.json, look.json, window_frame.json, manifest.json)';
    });
  }

  void _rescanPacks(bool zh) {
    final activeBefore = desktopPackRuntime.activePackId;
    desktopPackRuntime.scanAndRegister(_rootDir, restoreActive: false);
    if (activeBefore != null) {
      final refreshed = desktopPackRuntime.byId(activeBefore);
      if (refreshed != null) {
        desktopPackRuntime.activate(
          refreshed,
          persist: false,
          playStartupSound: false,
        );
      }
    }
    setState(() {
      _status = zh ? '已刷新自定义风格目录' : 'Refreshed custom styles directory';
    });
  }

  void _deletePack(DesktopPackBundle pack, bool zh) {
    final wasActive = desktopPackRuntime.activePackId == pack.id;
    deleteDesktopPackDirectory(pack);
    desktopPackRuntime.scanAndRegister(_rootDir, restoreActive: false);
    if (wasActive) {
      desktopPackRuntime.deactivate(persist: true, clearManifestOverride: true);
    }
    setState(() {
      _status = zh ? '已删除风格「${pack.zhName}」' : 'Deleted style "${pack.name}"';
    });
  }

  void _openFolder(String path) {
    try {
      Directory(path).createSync(recursive: true);
    } on Object {
      // Best-effort folder creation before opening.
    }
    unawaited(spawnDetachedFireAndForget('xdg-open', <String>[path]));
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final p = KitSettingsThemePalette.of(context);
    final extensions = shellNativeExtensions.extensions;
    final activeOverride = shellManifestRegistry.activeOverrideId;
    final activeId = activeOverride ?? kitPreset.value;
    final extraPresets = ShellPreset.registeredBuiltins;
    final scan = discoverDesktopPacks(_rootDir);
    final packs = scan.packs;
    final shellsDir = '${_rootDir.path}/shells';

    const installClassicCmd = 'sh tools/install_packs.sh denial_classic_shells';
    const installAllCmd = 'sh tools/install_packs.sh --all';
    const applyCmd = 'denial-plugins apply';

    final slotNames = <({String id, String en, String zh})>[
      (id: 'windowFrame', en: 'Window Frame', zh: '窗口标题栏与边框'),
      (id: 'primaryBar', en: 'Top / Edge Bar', zh: '主状态栏'),
      (id: 'primaryDock', en: 'Dock / Taskbar', zh: '程序坞 / 任务栏'),
      (id: 'primaryPanel', en: 'Control Center / Start', zh: '控制中心 / 开始菜单'),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (_status != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: KitSettingsBanner(
              message: _status!,
              accentTone: true,
              actionLabel: zh ? '关闭' : 'Dismiss',
              onAction: () => setState(() => _status = null),
            ),
          ),
        KitSettingsSection(
          title: zh ? '已安装的原生桌面包' : 'Installed Native Desktop Packs',
          note: zh
              ? '核心仅内置 macOS 液态玻璃默认风格。其他风格包以独立 Denial @Plugin() 按需安装。'
              : 'Core ships only the macOS Liquid Glass default. Additional packs install on demand as Denial @Plugin() extensions.',
          children: <Widget>[
            KitSettingsRow(
              label: 'macOS Liquid Glass',
              note: zh ? '内置默认风格 (mac)' : 'Built-in core default (mac)',
              trailing: desktopPackRuntime.activePackId == null &&
                      activeId == 'mac'
                  ? _ActiveBadge(zh: zh, color: p.accent)
                  : const SizedBox.shrink(),
            ),
            if (extensions.isEmpty && extraPresets.isEmpty)
              KitSettingsRow(
                label: zh ? '尚未安装额外桌面包' : 'No additional desktop packs installed',
                note: zh
                    ? '通过 denial-plugins add 安装 denial_classic_shells 或 dux_shell，然后运行 denial-plugins apply。'
                    : 'Install denial_classic_shells or dux_shell with denial-plugins add, then run denial-plugins apply.',
                trailing: const SizedBox.shrink(),
              )
            else
              for (final ext in extensions)
                KitSettingsRow(
                  label: ext.name,
                  note:
                      '${ext.id} / v${ext.version} / ${zh ? "优先级" : "priority"} ${ext.priority}'
                      '${ext.shaderAssets.isEmpty ? "" : " / ${ext.shaderAssets.length} ${zh ? "着色器" : "shaders"}"}',
                  trailing: ext.id == activeId
                      ? _ActiveBadge(zh: zh, color: p.accent)
                      : Text(
                          zh ? '已加载' : 'Loaded',
                          style: KitSettingsType.caption(context),
                        ),
                ),
          ],
        ),
        KitSettingsSection(
          title: zh ? '我的风格（纯 JSON 目录包）' : 'My Styles (Pure-JSON Folder Packs)',
          note: zh
              ? '每个用户风格是一个包含 4 个 JSON 的独立文件夹，可随时克隆、编辑、分享或导入，无运行时脚本依赖。'
              : 'Each user style lives in its own 4-JSON folder for cloning, editing, sharing, and importing with zero script runtime.',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              KitSettingsButton(
                label: zh ? '克隆当前风格' : 'Clone Active Style',
                icon: KitIcons.plus,
                primary: true,
                onTap: () => _cloneActivePreset(zh),
              ),
              const SizedBox(width: 8),
              KitSettingsButton(
                label: zh ? '重新扫描' : 'Rescan',
                icon: Icons.refresh_rounded,
                onTap: () => _rescanPacks(zh),
              ),
            ],
          ),
          children: <Widget>[
            if (desktopPackRuntime.activePackId != null)
              KitSettingsRow(
                label: zh ? '当前使用中的自定义风格' : 'Active Custom Style',
                note:
                    desktopPackRuntime.activeDisplayName(zh: zh) ??
                    desktopPackRuntime.activePackId!,
                trailing: KitSettingsButton(
                  label: zh ? '切回官方风格' : 'Return to Official',
                  onTap: () => _deactivatePack(zh),
                ),
              ),
            if (packs.isEmpty)
              KitSettingsRow(
                label: zh ? '还没有自定义风格' : 'No custom styles yet',
                note: zh
                    ? '点击右上角「克隆当前风格」生成可编辑副本，或将纯 JSON 风格文件夹放入存储目录。'
                    : 'Click "Clone Active Style" above to create an editable copy, or place a pure-JSON style folder in the directory.',
                trailing: const SizedBox.shrink(),
              )
            else
              for (final pack in packs)
                _buildPackRow(
                  context,
                  pack,
                  desktopPackRuntime.activePackId == pack.id,
                  zh,
                  p,
                ),
            KitSettingsRow(
              label: zh ? '风格存储目录' : 'Styles Folder',
              note: shellsDir,
              trailing: KitSettingsButton(
                label: zh ? '打开目录' : 'Open Folder',
                icon: Icons.folder_open_rounded,
                onTap: () => _openFolder(shellsDir),
              ),
            ),
          ],
        ),
        KitSettingsSection(
          title: zh ? '槽位混搭' : 'Slot Mix & Match',
          note: zh
              ? '保留当前桌面风格，单独借用其他风格包的窗口边框、顶栏、程序坞或控制中心。'
              : 'Keep your active style and swap just the Window Frame, Bar, Dock, or Control Center from another pack.',
          trailing: desktopSlotOverrides.activeSlotOverrides.isNotEmpty
              ? KitSettingsButton(
                  label: zh ? '清空全部混搭' : 'Reset Mixes',
                  onTap: () {
                    desktopSlotOverrides.clearAllOverrides();
                    kitWindowFrameOverride.value = null;
                  },
                )
              : null,
          children: <Widget>[
            for (final slot in slotNames)
              _buildSlotOverrideRow(
                context,
                slotId: slot.id,
                label: zh ? slot.zh : slot.en,
                packs: packs,
                zh: zh,
              ),
          ],
        ),
        KitSettingsSection(
          title: zh ? '按需安装与卸载原生包' : 'Install & Remove Native Packs',
          note: zh
              ? '原生桌面包通过 Denial 插件管理器管理，增删后重新应用组合即可生效。'
              : 'Manage native desktop packs through the Denial plugin CLI and re-apply composition.',
          children: <Widget>[
            KitSettingsRow(
              label: zh ? '安装经典 7 风格合集' : 'Install classic 7-style bundle',
              note: installClassicCmd,
              trailing: KitSettingsButton(
                label: zh ? '复制' : 'Copy',
                icon: Icons.copy_rounded,
                onTap: () => _copy(installClassicCmd, zh),
              ),
            ),
            KitSettingsRow(
              label: zh ? '批量安装全部原生包' : 'Install all bundled packs',
              note: installAllCmd,
              trailing: KitSettingsButton(
                label: zh ? '复制' : 'Copy',
                icon: Icons.copy_rounded,
                onTap: () => _copy(installAllCmd, zh),
              ),
            ),
            KitSettingsRow(
              label: zh ? '移除桌面包' : 'Remove a desktop pack',
              note: 'denial-plugins remove <pack_name>',
              trailing: KitSettingsButton(
                label: zh ? '复制' : 'Copy',
                icon: Icons.copy_rounded,
                onTap: () => _copy('denial-plugins remove <pack_name>', zh),
              ),
            ),
            KitSettingsRow(
              label: zh ? '应用插件组合' : 'Apply plugin composition',
              note: applyCmd,
              trailing: KitSettingsButton(
                label: zh ? '复制' : 'Copy',
                icon: Icons.copy_rounded,
                onTap: () => _copy(applyCmd, zh),
              ),
            ),
          ],
        ),
        const WindowAppRulesCard(),
        KitSettingsSection(
          title: zh ? '应用窗口按钮同步（GTK / Chrome）' : 'Window Controls Sync (GTK / Chrome)',
          note: zh
              ? '默认关闭；开启后将当前风格的红绿灯与按钮位置同步到 GTK3、GTK4 及使用 GTK 主题的 Chrome 窗口，关闭即无损还原。'
              : 'Off by default. Syncs traffic lights and button layout into GTK3, GTK4, and GTK-themed Chrome windows; turning off restores cleanly.',
          children: <Widget>[
            ValueListenableBuilder<bool>(
              valueListenable: kitGtkWindowControlsSync,
              builder: (context, syncControls, _) => KitSettingsRow(
                label: zh
                    ? '同步红绿灯到 GTK / Chrome 应用窗口'
                    : 'Sync Traffic Lights to GTK / Chrome Windows',
                note: zh
                    ? '写入前保留原有配置，随时可关闭还原'
                    : 'Preserves previous configuration and restores cleanly when disabled',
                trailing: KitSwitch(
                  value: syncControls,
                  onChanged: setKitGtkWindowControlsSync,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildPackRow(
    BuildContext context,
    DesktopPackBundle pack,
    bool isActive,
    bool zh,
    KitSettingsThemePalette p,
  ) {
    final parts = <String>[
      if (pack.look != null) (zh ? '外观配色' : 'Look'),
      if (pack.windowFrame != null) (zh ? '窗口边框' : 'Window Frame'),
      if (pack.manifest != null) (zh ? '桌面布局' : 'Layout'),
      if (pack.soundsDirPath != null) (zh ? '音效' : 'Sounds'),
      if (pack.fontsDirPath != null) (zh ? '字体' : 'Fonts'),
      if (pack.appThemes.hasAny) (zh ? '应用主题' : 'App Themes'),
    ];
    final summary = pack.hasErrors
        ? pack.diagnostics.first.message
        : (parts.isEmpty
              ? (zh ? '空白风格' : 'Empty style')
              : '${zh ? "包含：" : "Includes: "}${parts.join(" / ")}');

    return KitSettingsRow(
      label: zh ? pack.zhName : pack.name,
      note: summary,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (pack.hasErrors)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(
                zh ? '有错误' : 'Error',
                style: KitSettingsType.caption(
                  context,
                  color: const Color(0xFFFF453A),
                ),
              ),
            ),
          if (isActive)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: _ActiveBadge(zh: zh, color: p.accent),
            ),
          KitSettingsButton(
            label: isActive ? (zh ? '停用' : 'Deactivate') : (zh ? '应用' : 'Apply'),
            primary: !isActive && !pack.hasErrors,
            onTap: isActive
                ? () => _deactivatePack(zh)
                : () => _activatePack(pack, zh),
          ),
          const SizedBox(width: 6),
          KitSettingsButton(
            label: zh ? '删除' : 'Delete',
            danger: true,
            onTap: () => _deletePack(pack, zh),
          ),
        ],
      ),
    );
  }

  Widget _buildSlotOverrideRow(
    BuildContext context, {
    required String slotId,
    required String label,
    required List<DesktopPackBundle> packs,
    required bool zh,
  }) {
    final activePackId = desktopSlotOverrides.activeSlotOverrides[slotId];
    final candidates = <DesktopPackBundle>[
      for (final p in packs)
        if ((slotId == 'windowFrame' && p.windowFrame != null) ||
            (slotId != 'windowFrame' &&
                p.manifest?.surfaceBySlot(slotId) != null))
          p,
    ];
    return KitSettingsRow(
      label: label,
      note: activePackId != null
          ? (zh ? '当前覆写包：$activePackId' : 'Overridden by: $activePackId')
          : (zh ? '跟随当前桌面预设' : 'Following active desktop'),
      trailing: Wrap(
        spacing: 6,
        children: <Widget>[
          KitSettingsChip(
            label: zh ? '默认' : 'Default',
            selected: activePackId == null,
            onTap: () {
              desktopSlotOverrides.setSlotOverride(slotId, null);
              if (slotId == 'windowFrame') kitWindowFrameOverride.value = null;
            },
          ),
          for (final cand in candidates)
            KitSettingsChip(
              label: zh ? cand.zhName : cand.name,
              selected: activePackId == cand.id,
              onTap: () {
                desktopSlotOverrides.setSlotOverride(slotId, cand.id);
                if (slotId == 'windowFrame' && cand.windowFrame != null) {
                  kitWindowFrameOverride.value = cand.windowFrame;
                }
              },
            ),
        ],
      ),
    );
  }
}

class _ActiveBadge extends StatelessWidget {
  const _ActiveBadge({required this.zh, required this.color});

  final bool zh;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        zh ? '当前使用中' : 'Active',
        style: KitSettingsType.caption(
          context,
          color: color,
        ).copyWith(fontWeight: FontWeight.w600),
      ),
    );
  }
}
