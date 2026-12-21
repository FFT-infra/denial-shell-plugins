import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_motion.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_settings_ui.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_services/kit_palette_export.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';

import '../bar_wallpaper_strip.dart';

/// Signature Hero Card 2 (`shell.appearance#templates`):
/// 6-role HCT live color swatch bar + sync status header with 1-click Sync /
/// Restore Backup + crisp 3-column visual icon grid for all 24 supported apps.
class AppThemingHeroCard extends StatelessWidget {
  const AppThemingHeroCard({
    required this.selectedApps,
    required this.injectApps,
    required this.useSymlink,
    required this.exporting,
    required this.restoring,
    required this.feedback,
    required this.onToggleApp,
    required this.onToggleInjectApp,
    required this.onSelectAll,
    required this.onExportNow,
    required this.onRestoreBackup,
    super.key,
  });

  final Set<String> selectedApps;
  final Set<String> injectApps;
  final bool useSymlink;
  final bool exporting;
  final bool restoring;
  final String? feedback;
  final ValueChanged<String> onToggleApp;
  final ValueChanged<String> onToggleInjectApp;
  final ValueChanged<bool> onSelectAll;
  final VoidCallback onExportNow;
  final VoidCallback onRestoreBackup;

  static ({IconData icon, Color tint, String enCat, String zhCat}) _appMeta(
    String appId,
  ) => switch (appId) {
    'kitty' => (
      icon: Icons.terminal_rounded,
      tint: const Color(0xffff9f0a),
      enCat: 'Terminal',
      zhCat: '终端',
    ),
    'alacritty' => (
      icon: Icons.code_rounded,
      tint: const Color(0xffff6b35),
      enCat: 'Terminal',
      zhCat: '终端',
    ),
    'ghostty' => (
      icon: Icons.bolt_rounded,
      tint: const Color(0xff5e5ce6),
      enCat: 'Terminal',
      zhCat: '终端',
    ),
    'foot' => (
      icon: Icons.keyboard_command_key_rounded,
      tint: const Color(0xff30a46c),
      enCat: 'Terminal',
      zhCat: '终端',
    ),
    'wezterm' => (
      icon: Icons.tab_rounded,
      tint: const Color(0xff0a84ff),
      enCat: 'Terminal',
      zhCat: '终端',
    ),
    'gtk3' => (
      icon: Icons.widgets_outlined,
      tint: const Color(0xff34c759),
      enCat: 'UI Toolkit',
      zhCat: '界面框架',
    ),
    'gtk4' => (
      icon: Icons.layers_outlined,
      tint: const Color(0xff32ade6),
      enCat: 'UI Toolkit',
      zhCat: '界面框架',
    ),
    'qt' => (
      icon: Icons.developer_board_rounded,
      tint: const Color(0xff41cd52),
      enCat: 'UI Toolkit',
      zhCat: '界面框架',
    ),
    'btop' => (
      icon: Icons.monitor_heart_outlined,
      tint: const Color(0xffff453a),
      enCat: 'System Monitor',
      zhCat: '系统监视',
    ),
    'fuzzel' => (
      icon: Icons.search_rounded,
      tint: const Color(0xffbf5af2),
      enCat: 'Launcher',
      zhCat: '启动器',
    ),
    'rofi' => (
      icon: Icons.apps_rounded,
      tint: const Color(0xffff375f),
      enCat: 'Launcher',
      zhCat: '启动器',
    ),
    'hyprland' => (
      icon: Icons.grid_view_rounded,
      tint: const Color(0xff64d2ff),
      enCat: 'Compositor',
      zhCat: '窗口合成器',
    ),
    'niri' => (
      icon: Icons.view_carousel_outlined,
      tint: const Color(0xffac8e68),
      enCat: 'Compositor',
      zhCat: '窗口合成器',
    ),
    'sway' => (
      icon: Icons.view_quilt_outlined,
      tint: const Color(0xff30d158),
      enCat: 'Compositor',
      zhCat: '窗口合成器',
    ),
    'mango' => (
      icon: Icons.dashboard_outlined,
      tint: const Color(0xffffb340),
      enCat: 'Compositor',
      zhCat: '窗口合成器',
    ),
    'vscode' => (
      icon: Icons.integration_instructions_outlined,
      tint: const Color(0xff007acc),
      enCat: 'Editor',
      zhCat: '编辑器',
    ),
    'neovim' => (
      icon: Icons.edit_note_rounded,
      tint: const Color(0xff57a143),
      enCat: 'Editor',
      zhCat: '编辑器',
    ),
    'zed' => (
      icon: Icons.flash_on_rounded,
      tint: const Color(0xff084ccf),
      enCat: 'Editor',
      zhCat: '编辑器',
    ),
    'emacs' => (
      icon: Icons.text_snippet_outlined,
      tint: const Color(0xff7f5ab6),
      enCat: 'Editor',
      zhCat: '编辑器',
    ),
    'helix' => (
      icon: Icons.data_object_rounded,
      tint: const Color(0xffa855f7),
      enCat: 'Editor',
      zhCat: '编辑器',
    ),
    'fcitx5' => (
      icon: Icons.translate_rounded,
      tint: const Color(0xff14b8a6),
      enCat: 'Input Method',
      zhCat: '输入法',
    ),
    'firefox' => (
      icon: Icons.public_rounded,
      tint: const Color(0xffff7139),
      enCat: 'Browser',
      zhCat: '浏览器',
    ),
    'cava' => (
      icon: Icons.graphic_eq_rounded,
      tint: const Color(0xffec4899),
      enCat: 'Visualizer',
      zhCat: '音频频谱',
    ),
    'starship' => (
      icon: Icons.rocket_launch_outlined,
      tint: const Color(0xffdd0b78),
      enCat: 'Shell Prompt',
      zhCat: '终端提示符',
    ),
    _ => (
      icon: Icons.palette_outlined,
      tint: const Color(0xff8e8e93),
      enCat: 'App',
      zhCat: '应用',
    ),
  };

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final dark = theme.brightness == Brightness.dark;
    final ink = theme.colors.textPrimary;
    final accent = style.accent(theme);
    final hct = dark
        ? BarWallpaperStripCache.latestHctDark
        : BarWallpaperStripCache.latestHctLight;

    final swatches = <(String en, String zh, Color color)>[
      ('Primary', '主色', hct != null ? Color(hct.primary) : accent),
      (
        'Secondary',
        '次色',
        hct != null ? Color(hct.secondary) : Color.lerp(accent, ink, 0.25)!,
      ),
      (
        'Tertiary',
        '点缀',
        hct != null
            ? Color(hct.tertiary)
            : Color.lerp(accent, const Color(0xffbf5af2), 0.45)!,
      ),
      (
        'Surface',
        '表面',
        hct != null ? Color(hct.surface) : theme.colors.panelBackground,
      ),
      (
        'Container',
        '容器',
        hct != null
            ? Color(hct.surfaceContainerHigh)
            : theme.colors.surfaceContainer,
      ),
      (
        'Accent',
        '强调',
        hct != null ? Color(hct.primaryContainer) : accent.withValues(alpha: 0.7),
      ),
    ];

    final total = kBuiltinPaletteTemplates.length;
    final count = selectedApps.length;
    final allSelected = count == total;

    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Container(
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: ink.withValues(alpha: dark ? 0.048 : 0.036),
              borderRadius: BorderRadius.circular(style.corner(14)),
              border: Border.all(
                color: ink.withValues(alpha: dark ? 0.09 : 0.10),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: <Widget>[
                          Text(
                            zh ? '已选 $count / $total 款应用' : '$count / $total Apps Selected',
                            style: KitSettingsType.rowLabel(context).copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          KitSettingsStatusPill(
                            label: useSymlink
                                ? (zh ? '符号链接模式' : 'Symlink')
                                : (zh ? '原子复制备份' : 'Atomic Copy'),
                            dotColor: accent,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    KitSettingsButton(
                      label: exporting
                          ? (zh ? '同步中…' : 'Syncing…')
                          : (zh ? '一键同步' : 'Sync Now'),
                      icon: Icons.bolt_rounded,
                      primary: true,
                      onTap: exporting ? null : onExportNow,
                    ),
                    const SizedBox(width: 6),
                    KitSettingsButton(
                      label: restoring
                          ? (zh ? '恢复中…' : 'Restoring…')
                          : (zh ? '恢复备份' : 'Restore'),
                      icon: KitIcons.arrowClockwise,
                      onTap: restoring ? null : onRestoreBackup,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                // 6-Role HCT Swatch Bar
                Row(
                  children: <Widget>[
                    for (var i = 0; i < swatches.length; i++) ...<Widget>[
                      if (i > 0) const SizedBox(width: 6),
                      Expanded(
                        child: Column(
                          children: <Widget>[
                            Container(
                              height: 28,
                              decoration: BoxDecoration(
                                color: swatches[i].$3,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: ink.withValues(alpha: 0.16),
                                  width: 0.7,
                                ),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              zh ? swatches[i].$2 : swatches[i].$1,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: KitSettingsType.note(context),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
                if (feedback != null) ...<Widget>[
                  const SizedBox(height: 8),
                  Text(
                    feedback!,
                    style: KitSettingsType.note(context, color: accent),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  zh
                      ? '选择需要联动换肤的系统应用（写入 ~/.config）'
                      : 'Choose System Apps to Sync (~/.config)',
                  style: KitSettingsType.sectionTitle(context),
                ),
              ),
              Pressable(
                onTap: () => onSelectAll(!allSelected),
                scale: 0.96,
                child: Text(
                  allSelected
                      ? (zh ? '取消全选' : 'Clear All')
                      : (zh ? '全选 $total 应用' : 'Select All $total'),
                  style: KitSettingsType.caption(
                    context,
                    color: accent,
                  ).copyWith(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // 3-Column Visual App Icon Grid
          LayoutBuilder(
            builder: (context, constraints) {
              const cols = 3;
              const gap = 8.0;
              final itemW = (constraints.maxWidth - gap * (cols - 1)) / cols;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: <Widget>[
                  for (final tpl in kBuiltinPaletteTemplates)
                    SizedBox(
                      width: itemW,
                      child: _AppThemingTile(
                        label: tpl.label,
                        meta: _appMeta(tpl.appId),
                        selected: selectedApps.contains(tpl.appId),
                        supportsInject: kPaletteInjectionTargets.containsKey(
                          tpl.appId,
                        ),
                        injected: injectApps.contains(tpl.appId),
                        zh: zh,
                        onTap: () => onToggleApp(tpl.appId),
                        onToggleInject: () => onToggleInjectApp(tpl.appId),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _AppThemingTile extends StatelessWidget {
  const _AppThemingTile({
    required this.label,
    required this.meta,
    required this.selected,
    required this.supportsInject,
    required this.injected,
    required this.zh,
    required this.onTap,
    required this.onToggleInject,
  });

  final String label;
  final ({IconData icon, Color tint, String enCat, String zhCat}) meta;
  final bool selected;
  final bool supportsInject;
  final bool injected;
  final bool zh;
  final VoidCallback onTap;
  final VoidCallback onToggleInject;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final dark = theme.brightness == Brightness.dark;
    final ink = theme.colors.textPrimary;
    final radius = BorderRadius.circular(style.corner(11));

    return Pressable(
      onTap: onTap,
      scale: 0.97,
      shape: radius,
      builder: (context, hovered, _) => AnimatedContainer(
        duration: KitMotion.duration(context, KitMotion.fade),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
          color: selected
              ? accent.withValues(alpha: dark ? 0.16 : 0.10)
              : hovered
              ? ink.withValues(alpha: dark ? 0.08 : 0.06)
              : ink.withValues(alpha: dark ? 0.042 : 0.032),
          borderRadius: radius,
          border: Border.all(
            color: selected
                ? accent.withValues(alpha: 0.55)
                : ink.withValues(alpha: dark ? 0.09 : 0.10),
            width: selected ? 1.2 : 0.8,
          ),
        ),
        child: Row(
          children: <Widget>[
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: meta.tint.withValues(alpha: dark ? 0.22 : 0.16),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(meta.icon, size: 15, color: meta.tint),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: KitSettingsType.caption(
                      context,
                      color: theme.colors.textPrimary,
                    ).copyWith(fontWeight: FontWeight.w600),
                  ),
                  Text(
                    zh ? meta.zhCat : meta.enCat,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: KitSettingsType.note(context).copyWith(fontSize: 10.5),
                  ),
                  if (supportsInject) ...<Widget>[
                    const SizedBox(height: 3),
                    Pressable(
                      onTap: onToggleInject,
                      scale: 0.94,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: injected
                              ? accent.withValues(alpha: dark ? 0.28 : 0.16)
                              : ink.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: injected
                                ? accent.withValues(alpha: 0.65)
                                : ink.withValues(alpha: 0.12),
                            width: 0.6,
                          ),
                        ),
                        child: Text(
                          zh ? '自动注入' : 'Auto Inject',
                          style: KitSettingsType.note(
                            context,
                            color: injected ? accent : theme.colors.textSecondary,
                          ).copyWith(fontSize: 9.5, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Icon(
              selected
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              size: 16,
              color: selected ? accent : theme.colors.textTertiary,
            ),
          ],
        ),
      ),
      child: const SizedBox.shrink(),
    );
  }
}
