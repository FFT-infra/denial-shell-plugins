import 'dart:async';
import 'dart:io';

import 'package:denial_design/kit_controls.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show ShellActionEnvelope, shellActions;
import 'package:denial_services/kit_palette_export.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';

import '../bar_wallpaper_strip.dart';
import 'settings_hero_cards.dart';

/// Tab 4 (`templates`) of canonical Hub 2 (`shell.appearance`):
/// Full 13-app Material HCT & 16-ANSI theme template exporter with Copy vs
/// Symlink deploy mode, GNOME `gsettings` color-scheme sync, custom templates
/// directory, post-export reload hook, Export Now, and 1-click Restore Backup.
class ShellAppearanceTemplatesTab extends StatefulWidget {
  const ShellAppearanceTemplatesTab({super.key});

  @override
  State<ShellAppearanceTemplatesTab> createState() =>
      _ShellAppearanceTemplatesTabState();
}

class _ShellAppearanceTemplatesTabState
    extends State<ShellAppearanceTemplatesTab> {
  late final TextEditingController _hookCtrl = TextEditingController(
    text: kitPaletteExportHook.value,
  );
  late final TextEditingController _customDirCtrl = TextEditingController(
    text: kitPaletteCustomTemplatesDir.value,
  );
  bool _exporting = false;
  bool _restoring = false;
  String? _feedback;

  @override
  void initState() {
    super.initState();
    kitPaletteExportEnabled.addListener(_changed);
    kitPaletteExportHook.addListener(_changed);
    kitPaletteCustomTemplatesDir.addListener(_changed);
    kitPaletteDeployApps.addListener(_changed);
    kitPaletteDeployUseSymlink.addListener(_changed);
    kitPaletteSyncGsettings.addListener(_changed);
  }

  @override
  void dispose() {
    kitPaletteExportEnabled.removeListener(_changed);
    kitPaletteExportHook.removeListener(_changed);
    kitPaletteCustomTemplatesDir.removeListener(_changed);
    kitPaletteDeployApps.removeListener(_changed);
    kitPaletteDeployUseSymlink.removeListener(_changed);
    kitPaletteSyncGsettings.removeListener(_changed);
    _hookCtrl.dispose();
    _customDirCtrl.dispose();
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

  void _selectAllApps(bool selectAll) {
    kitPaletteDeployApps.value = selectAll
        ? <String>{for (final t in kBuiltinPaletteTemplates) t.appId}
        : <String>{};
  }

  Future<void> _exportNow(BuildContext context) async {
    if (_exporting) return;
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final dark = theme.brightness == Brightness.dark;
    final accent = style.accent(theme);

    kitPaletteExportHook.value = _hookCtrl.text.trim();
    kitPaletteCustomTemplatesDir.value = _customDirCtrl.text.trim();

    setState(() {
      _exporting = true;
      _feedback = null;
    });

    final tokens = KitPaletteTokens(
      dark: dark,
      accentHex: KitPaletteTokens.hexRgb(accent.toARGB32()),
      accentTextHex: KitPaletteTokens.hexRgb(style.onPlate(theme).toARGB32()),
      surfaceHex: KitPaletteTokens.hexRgb(
        theme.colors.panelBackground.toARGB32(),
      ),
      panelHex: KitPaletteTokens.hexRgba(
        theme.colors.panelBackground
            .withValues(alpha: dark ? 0.86 : 0.90)
            .toARGB32(),
      ),
      inkHex: KitPaletteTokens.hexRgb(theme.colors.textPrimary.toARGB32()),
      mutedHex: KitPaletteTokens.hexRgb(theme.colors.textSecondary.toARGB32()),
      borderHex: KitPaletteTokens.hexRgba(
        theme.colors.textPrimary
            .withValues(alpha: dark ? 0.14 : 0.12)
            .toARGB32(),
      ),
      lookId: style.id,
    );
    final rawHook = kitPaletteExportHook.value.trim();
    final rawCustomDir = kitPaletteCustomTemplatesDir.value.trim();
    final ok = await KitPaletteExport.exportIfEnabled(
      enabled: true,
      tokens: tokens,
      hct: dark
          ? BarWallpaperStripCache.latestHctDark
          : BarWallpaperStripCache.latestHctLight,
      customTemplatesDir:
          rawCustomDir.isEmpty ? null : Directory(rawCustomDir),
      deployApps: kitPaletteDeployApps.value,
      useSymlink: kitPaletteDeployUseSymlink.value,
      syncGsettings: kitPaletteSyncGsettings.value,
      hookCommandString: rawHook.isEmpty ? null : rawHook,
    );
    if (!mounted) return;
    setState(() {
      _exporting = false;
      _feedback = ok
          ? (zh
                ? '已成功导出 13 应用主题模板（已部署 ${kitPaletteDeployApps.value.length} 个应用）。'
                : 'Exported 13 app templates (${kitPaletteDeployApps.value.length} deployed to ~/.config).')
          : (zh ? '导出失败，请检查缓存与目录权限。' : 'Export failed; check cache and directory permissions.');
    });
  }

  Future<void> _restoreBackup(bool zh) async {
    if (_restoring) return;
    setState(() {
      _restoring = true;
      _feedback = null;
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
      _feedback = restored > 0
          ? (zh ? '已恢复 $restored 个自动备份文件。' : 'Restored $restored backed-up files.')
          : (zh ? '暂无可恢复的色板备份。' : 'No palette backup available to restore.');
    });
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final cacheDir = KitPaletteExport.defaultDirectory()?.path;
    final defaultTplDir = KitPaletteExport.defaultTemplatesDirectory()?.path;
    final pathLabel = cacheDir != null
        ? '$cacheDir/ (13 apps, colors.json, palette.css)'
        : '~/.cache/denial/ (13 apps, colors.json, palette.css)';
    final selectedApps = kitPaletteDeployApps.value;

    return KitSettingsScrollView(
      children: <Widget>[
        KitSettingsAnchor(
          anchorId: 'appearance.templates',
          child: AppThemingHeroCard(
            selectedApps: selectedApps,
            useSymlink: kitPaletteDeployUseSymlink.value,
            exporting: _exporting,
            restoring: _restoring,
            feedback: _feedback,
            onToggleApp: _toggleDeployApp,
            onSelectAll: _selectAllApps,
            onExportNow: () => unawaited(_exportNow(context)),
            onRestoreBackup: () => unawaited(_restoreBackup(zh)),
          ),
        ),
        KitSettingsSection(
          title: zh ? '自动同步与部署方式' : 'Auto-Sync & Deploy Mode',
          note: zh
              ? '壁纸取色或明暗切换时自动生成 13 款应用主题文件，覆写前自动保留时间戳备份。'
              : 'Generates Material HCT and 16-ANSI themes on wallpaper or dark/light switch with automatic timestamped backups.',
          children: <Widget>[
            KitSettingsToggle(
              label: zh ? '壁纸或明暗切换时自动导出' : 'Auto-export on theme / wallpaper change',
              note: pathLabel,
              value: kitPaletteExportEnabled.value,
              onChanged: (v) => kitPaletteExportEnabled.value = v,
            ),
            KitSettingsSegmentedRow<bool>(
              label: zh ? '文件部署方式' : 'Deploy Mode',
              note: zh
                  ? '复制模式执行原子写盘并备份原文件；符号链接模式将 ~/.config 链接至缓存文件。'
                  : 'Copy performs atomic file writes with backup; Symlink links ~/.config targets to cache files.',
              value: kitPaletteDeployUseSymlink.value,
              options: <KitSegmentOption<bool>>[
                KitSegmentOption<bool>(
                  value: false,
                  label: zh ? '原子复制 (Copy)' : 'Atomic Copy',
                ),
                KitSegmentOption<bool>(
                  value: true,
                  label: zh ? '符号链接 (Symlink)' : 'Symlink',
                ),
              ],
              onChanged: (v) => kitPaletteDeployUseSymlink.value = v,
            ),
            KitSettingsToggle(
              label: zh ? '同步 GNOME 深浅色偏好 (gsettings)' : 'Sync GNOME color-scheme (gsettings)',
              note: zh
                  ? '主题明暗变化时同步执行 gsettings set org.gnome.desktop.interface color-scheme。'
                  : 'Runs gsettings set org.gnome.desktop.interface color-scheme prefer-dark/prefer-light.',
              value: kitPaletteSyncGsettings.value,
              onChanged: (v) => kitPaletteSyncGsettings.value = v,
            ),
          ],
        ),
        KitSettingsAdvancedSection(
          title: zh ? '高级与开发者（自定义模板与刷新命令）' : 'Advanced & Developer (Custom Templates & Hook)',
          subtitle: zh
              ? '配置额外 *.tpl 模板目录与导出后的重载命令'
              : 'Configure custom *.tpl templates folder and post-export reload command',
          icon: Icons.terminal_rounded,
          children: <Widget>[
            KitSettingsSection(
              title: zh ? '自定义模板与刷新命令' : 'Custom Templates & Reload Command',
              children: <Widget>[
                KitSettingsRow(
                  label: zh ? '自定义模板目录（可选）' : 'Custom templates directory (optional)',
                  note: zh
                      ? '留空默认扫描 ${defaultTplDir ?? '~/.config/denial/templates'} 下的 *.tpl / *.tmpl 文件。'
                      : 'Leave empty to scan *.tpl / *.tmpl inside ${defaultTplDir ?? '~/.config/denial/templates'}.',
                  stacked: true,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      SizedBox(
                        width: 320,
                        child: KitSettingsTextField(
                          controller: _customDirCtrl,
                          autofocus: false,
                          maxLength: 240,
                          hint: defaultTplDir ?? '~/.config/denial/templates',
                          onSubmitted: () => kitPaletteCustomTemplatesDir.value =
                              _customDirCtrl.text.trim(),
                        ),
                      ),
                      const SizedBox(width: 8),
                      KitSettingsButton(
                        label: zh ? '保存' : 'Save',
                        onTap: () => kitPaletteCustomTemplatesDir.value =
                            _customDirCtrl.text.trim(),
                      ),
                    ],
                  ),
                ),
                KitSettingsRow(
                  label: zh ? '导出后重载命令（可选）' : 'Post-export reload hook (optional)',
                  note: zh
                      ? '支持引号参数与 && 串联命令，安全无 shell 注入。'
                      : 'Supports quoted arguments and && chains safely without sh -c.',
                  stacked: true,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      SizedBox(
                        width: 320,
                        child: KitSettingsTextField(
                          controller: _hookCtrl,
                          autofocus: false,
                          maxLength: 240,
                          hint: 'e.g. killall -USR1 kitty && pkill -USR2 btop',
                          onSubmitted: () =>
                              kitPaletteExportHook.value = _hookCtrl.text.trim(),
                        ),
                      ),
                      const SizedBox(width: 8),
                      KitSettingsButton(
                        label: zh ? '保存' : 'Save',
                        onTap: () =>
                            kitPaletteExportHook.value = _hookCtrl.text.trim(),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}
