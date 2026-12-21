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
    show shellManifestRegistry;
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:denial_module_engine/shell_preset.dart';
import 'package:denial_module_engine/shell_script_runtime.dart'
    show shellScriptManager;
import 'package:denial_services/detached_run.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';

import '../surface/shell_window_frame_sync.dart'
    show kitGtkWindowControlsSync, setKitGtkWindowControlsSync;
import 'window_app_rules_card.dart';

/// Directory-based Desktop Packs, single-slot mix-and-match overrides,
/// one-click built-in preset cloning, hot reload, and opt-in external app theme
/// atomic backup/restore management card.
class DesktopPacksManagerCard extends StatefulWidget {
  const DesktopPacksManagerCard({super.key});

  @override
  State<DesktopPacksManagerCard> createState() =>
      _DesktopPacksManagerCardState();
}

class _DesktopPacksManagerCardState extends State<DesktopPacksManagerCard> {
  String? _status;
  bool _syncAppThemes = kitStore.read()['packAppThemeSyncEnabled'] == true;

  Directory get _rootDir => kitStore.file?.parent ?? Directory.systemTemp;

  DesktopAppThemeLinker get _appThemeLinker {
    final home = Platform.environment['HOME'] ?? '/';
    final xdgConfig = Platform.environment['XDG_CONFIG_HOME'];
    final configHome = Directory(
      (xdgConfig != null && xdgConfig.trim().isNotEmpty)
          ? xdgConfig.trim()
          : '$home/.config',
    );
    return DesktopAppThemeLinker(
      configHome: configHome,
      backupDir: Directory('${_rootDir.path}/pack-backups'),
    );
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    shellManifestRegistry.addListener(_changed);
    desktopSlotOverrides.addListener(_changed);
    desktopPackRuntime.addListener(_changed);
    shellScriptManager.addListener(_changed);
  }

  @override
  void dispose() {
    shellManifestRegistry.removeListener(_changed);
    desktopSlotOverrides.removeListener(_changed);
    desktopPackRuntime.removeListener(_changed);
    shellScriptManager.removeListener(_changed);
    super.dispose();
  }

  Future<void> _activatePack(DesktopPackBundle pack, bool zh) async {
    desktopPackRuntime.activate(pack, persist: true, playStartupSound: true);
    setState(() {
      _status = zh
          ? '已激活桌面包「${pack.zhName}」'
          : 'Activated desktop pack "${pack.name}"';
    });
  }

  void _deactivatePack(bool zh) {
    desktopPackRuntime.deactivate(persist: true, clearManifestOverride: true);
    final preset = ShellPreset.byId(kitPreset.value);
    setState(() {
      _status = zh
          ? '已恢复内置预设「${preset.label}」并还原原系统应用主题'
          : 'Restored built-in preset "${preset.label}" and original app themes';
    });
  }

  Future<void> _cloneActivePreset(bool zh) async {
    final preset = ShellPreset.byId(kitPreset.value);
    final manifest = shellManifestRegistry.resolveActive(preset.id);
    if (manifest == null) return;
    final cloned = clonePresetToDesktopPack(
      rootDirectory: _rootDir,
      manifest: manifest,
      look: kitStyle.value.look,
    );
    await shellScriptManager.reloadAll();
    if (!mounted) return;
    setState(() {
      _status = zh
          ? '已克隆到 ${cloned.directoryPath}（含 pack.json、look.json、window_frame.json、manifest.json）'
          : 'Cloned to ${cloned.directoryPath} (pack.json, look.json, window_frame.json, manifest.json)';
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
    final scan = discoverDesktopPacks(_rootDir);
    final packs = scan.packs;
    final activeOverride = shellManifestRegistry.activeOverrideId;
    final shellsDir = '${_rootDir.path}/shells';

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
          title: zh ? '我的桌面风格' : 'My Desktop Styles',
          note: zh
              ? '每个风格都是独立的文件夹，可随时克隆、编辑、分享或导入社区风格。'
              : 'Each style lives in its own folder so you can clone, edit, share, or import community styles.',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              KitSettingsButton(
                label: zh ? '克隆当前风格' : 'Clone Active Style',
                icon: KitIcons.plus,
                primary: true,
                onTap: () => unawaited(_cloneActivePreset(zh)),
              ),
              const SizedBox(width: 8),
              KitSettingsButton(
                label: zh ? '重新扫描' : 'Rescan',
                icon: Icons.refresh_rounded,
                onTap: () {
                  final activeBefore = desktopPackRuntime.activePackId;
                  desktopPackRuntime.scanAndRegister(
                    _rootDir,
                    restoreActive: false,
                  );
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
                  unawaited(shellScriptManager.reloadAll());
                  setState(() {
                    _status = zh ? '已刷新桌面风格目录' : 'Refreshed desktop styles directory';
                  });
                },
              ),
            ],
          ),
          children: <Widget>[
            if (activeOverride != null)
              KitSettingsRow(
                label: zh ? '当前使用中的自定义风格' : 'Active Custom Style',
                note:
                    desktopPackRuntime.activeDisplayName(zh: zh) ??
                    activeOverride,
                trailing: KitSettingsButton(
                  label: zh ? '切回官方风格' : 'Return to Official',
                  onTap: () => _deactivatePack(zh),
                ),
              ),
            if (packs.isEmpty)
              KitSettingsRow(
                label: zh ? '还没有自定义风格' : 'No custom styles yet',
                note: zh
                    ? '点击右上角「克隆当前风格」生成可编辑副本，或将风格文件夹放入存储目录。'
                    : 'Click "Clone Active Style" above to create an editable copy, or place a style folder in the directory.',
                trailing: const SizedBox.shrink(),
              )
            else
              for (final pack in packs)
                _buildPackRow(context, pack, activeOverride == pack.id, zh, p),
            KitSettingsRow(
              label: zh ? '风格存储目录' : 'Styles Folder',
              note: zh
                  ? '本地目录：~/.config/denial/plugins/shells（支持放入自定义风格）'
                  : 'Folder: ~/.config/denial/plugins/shells',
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
              ? '保留当前桌面风格，单独借用其他风格的窗口边框、顶栏、程序坞或控制中心。'
              : 'Keep your active style and swap just the Window Frame, Bar, Dock, or Control Center from another style.',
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
        const WindowAppRulesCard(),
        KitSettingsSection(
          title: zh ? '应用外观联动（GTK / Qt）' : 'External App Theme Sync (GTK / Qt)',
          note: zh
              ? '默认仅改变桌面外壳；开启后才写入风格自带的 GTK3/GTK4/Qt6 主题，关闭或切回时自动无损还原。'
              : 'Off by default. When enabled, applies bundled GTK3/GTK4/Qt6 themes with automatic backup and restore.',
          children: <Widget>[
            ValueListenableBuilder<bool>(
              valueListenable: kitGtkWindowControlsSync,
              builder: (context, syncControls, _) => KitSettingsRow(
                label: zh
                    ? '同步红绿灯到 GTK / Chrome 应用窗口'
                    : 'Sync Traffic Lights to GTK / Chrome Windows',
                note: zh
                    ? '默认关闭；开启后自动将当前风格的红绿灯与按钮位置同步到 GTK3、GTK4 及使用 GTK 主题的 Chrome 窗口，关闭即无损还原。'
                    : 'Off by default. Syncs traffic lights and button layout into GTK3, GTK4, and GTK-themed Chrome windows; turning off restores cleanly.',
                trailing: KitSwitch(
                  value: syncControls,
                  onChanged: setKitGtkWindowControlsSync,
                ),
              ),
            ),
            KitSettingsRow(
              label: zh ? '同步风格自带的外部应用主题' : 'Sync Bundled GTK / Qt Themes',
              note: zh
                  ? '写入前自动备份原 ~/.config/gtk-* 与 qt6ct 配置'
                  : 'Automatically backs up existing ~/.config/gtk-* and qt6ct configs before writing',
              trailing: KitSwitch(
                value: _syncAppThemes,
                onChanged: (next) {
                  setState(() => _syncAppThemes = next);
                  kitStore.put('packAppThemeSyncEnabled', next);
                  if (!next) {
                    _appThemeLinker.restoreOriginalThemes();
                  }
                },
              ),
            ),
            KitSettingsRow(
              label: zh ? '还原原系统应用主题备份' : 'Restore Original System Theme Backup',
              note: zh
                  ? '立即恢复切换风格前的原始 GTK / Qt 配置文件'
                  : 'Immediately restores pre-style GTK and Qt configuration files byte-for-byte',
              trailing: KitSettingsButton(
                label: zh ? '一键还原' : 'Restore Backup',
                onTap: () {
                  final ok = _appThemeLinker.restoreOriginalThemes();
                  setState(() {
                    _status = ok
                        ? (zh ? '已无损还原原始应用主题配置' : 'Restored original app theme backup')
                        : (zh ? '当前无待还原的备份' : 'No active backup to restore');
                  });
                },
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
      if (pack.hasScript) (zh ? '脚本扩展' : 'Script'),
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
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: p.accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  zh ? '当前使用中' : 'Active',
                  style: KitSettingsType.caption(
                    context,
                    color: p.accent,
                  ).copyWith(fontWeight: FontWeight.w600),
                ),
              ),
            ),
          KitSettingsButton(
            label: isActive ? (zh ? '停用' : 'Deactivate') : (zh ? '应用' : 'Apply'),
            primary: !isActive && !pack.hasErrors,
            onTap: isActive
                ? () => _deactivatePack(zh)
                : () => unawaited(_activatePack(pack, zh)),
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
