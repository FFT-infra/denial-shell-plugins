import 'dart:io';

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_flutter_sdk/wallpaper.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';

import 'omni_launcher_models.dart';
import 'omni_launcher_sources.dart';

/// Quick Look split preview pane for the currently highlighted
/// [OmniLauncherEntry] (toggled with `Space` or always shown in Bento skin).
class OmniLauncherPreviewPane extends StatelessWidget {
  const OmniLauncherPreviewPane({
    required this.entry,
    required this.services,
    required this.filePreview,
    required this.onActivate,
    required this.onCopy,
    this.onToggleDockPin,
    super.key,
  });

  final OmniLauncherEntry? entry;
  final ShellServices services;
  final OmniFilePreviewData? filePreview;
  final VoidCallback onActivate;
  final VoidCallback onCopy;
  final VoidCallback? onToggleDockPin;

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    final muted = theme.colors.textSecondary;
    final accent = style.accent(theme);
    final dark = theme.brightness == Brightness.dark;
    final item = entry;

    if (item == null) {
      return Center(
        child: Text(
          zh ? '选择任意条目查看快速预览' : 'Select an item for Quick Look preview',
          style: KitTypography.caption.copyWith(color: muted),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: ink.withValues(alpha: dark ? 0.04 : 0.035),
        borderRadius: BorderRadius.circular(style.corner(14)),
        border: Border.all(color: ink.withValues(alpha: 0.08), width: 0.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _buildVisualHero(context, item, theme, accent, dark),
          const SizedBox(height: 10),
          Text(
            item.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: KitTypography.title.copyWith(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: ink,
            ),
          ),
          if (item.subtitle.isNotEmpty) ...<Widget>[
            const SizedBox(height: 3),
            Text(
              item.subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: KitTypography.caption.copyWith(fontSize: 11.5, color: muted),
            ),
          ],
          const SizedBox(height: 10),
          Expanded(
            child: SingleChildScrollView(
              child: _buildDetailsBody(context, item, theme, ink, muted, zh),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              _PreviewActionButton(
                icon: Icons.keyboard_return_rounded,
                label: _primaryActionLabel(item, zh),
                primary: true,
                onTap: onActivate,
              ),
              _PreviewActionButton(
                icon: Icons.copy_rounded,
                label: zh ? '复制' : 'Copy',
                onTap: onCopy,
              ),
              if (item.supportsDockPin && onToggleDockPin != null)
                _PreviewActionButton(
                  icon: item.isPinnedToDock
                      ? Icons.push_pin_rounded
                      : Icons.push_pin_outlined,
                  label: item.isPinnedToDock
                      ? (zh ? '取消固定 Dock' : 'Unpin Dock')
                      : (zh ? '固定到 Dock' : 'Pin to Dock'),
                  onTap: onToggleDockPin!,
                ),
            ],
          ),
        ],
      ),
    );
  }

  String _primaryActionLabel(OmniLauncherEntry item, bool zh) =>
      switch (item.mode) {
        OmniLauncherMode.apps => zh ? '启动应用' : 'Launch',
        OmniLauncherMode.files => zh ? '打开文件' : 'Open',
        OmniLauncherMode.clipboard => zh ? '粘贴/复制' : 'Copy',
        OmniLauncherMode.calc => zh ? '复制结果' : 'Copy Result',
        OmniLauncherMode.wallpaper => zh ? '应用壁纸' : 'Apply Wallpaper',
        OmniLauncherMode.settings => zh ? '打开设置' : 'Open Setting',
        OmniLauncherMode.actions => zh ? '执行动作' : 'Run Action',
        OmniLauncherMode.scripts => zh ? '运行扩展' : 'Run',
        OmniLauncherMode.all => zh ? '打开' : 'Open',
      };

  Widget _buildVisualHero(
    BuildContext context,
    OmniLauncherEntry item,
    ShellThemeData theme,
    Color accent,
    bool dark,
  ) {
    final style = KitStyle.of(context);
    if (item.mode == OmniLauncherMode.calc) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          color: accent.withValues(alpha: dark ? 0.16 : 0.10),
          borderRadius: BorderRadius.circular(style.corner(11)),
          border: Border.all(color: accent.withValues(alpha: 0.35), width: 0.8),
        ),
        child: Text(
          item.mathResult ?? item.title,
          style: KitTypography.display.copyWith(
            fontSize: 26,
            fontWeight: FontWeight.w700,
            color: accent,
          ),
        ),
      );
    }

    if (item.mode == OmniLauncherMode.wallpaper) {
      final candidate = item.metadata['candidate'];
      if (candidate is WallpaperCandidate) {
        final provider = wallpaperCandidateImageProvider(
          candidate,
          cacheHeight: 220,
        );
        if (provider != null) {
          return ClipRRect(
            borderRadius: BorderRadius.circular(style.corner(10)),
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: Image(
                image: provider,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          );
        }
      }
    }

    if (item.mode == OmniLauncherMode.files &&
        filePreview != null &&
        filePreview!.exists &&
        filePreview!.isImage) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(style.corner(10)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 150),
          child: Image.file(
            File(filePreview!.path),
            fit: BoxFit.contain,
            cacheWidth: 480,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
        ),
      );
    }

    if (item.mode == OmniLauncherMode.apps && item.appId != null) {
      return Row(
        children: <Widget>[
          SizedBox(
            width: 48,
            height: 48,
            child: services.buildApplicationIcon(context, item.appId!),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              item.badge,
              style: KitTypography.caption.copyWith(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: accent,
              ),
            ),
          ),
        ],
      );
    }

    return Row(
      children: <Widget>[
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: dark ? 0.18 : 0.12),
            borderRadius: BorderRadius.circular(style.corner(10)),
          ),
          child: Icon(
            kitIconForName(item.iconName),
            size: 20,
            color: accent,
          ),
        ),
        const SizedBox(width: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: theme.colors.textPrimary.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            item.badge,
            style: KitTypography.caption.copyWith(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: theme.colors.textSecondary,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDetailsBody(
    BuildContext context,
    OmniLauncherEntry item,
    ShellThemeData theme,
    Color ink,
    Color muted,
    bool zh,
  ) {
    final rows = <(String, String)>[];
    if (item.mode == OmniLauncherMode.apps) {
      rows.add((zh ? '桌面 ID' : 'Desktop ID', item.desktopId ?? item.id));
      rows.add((zh ? '应用 ID' : 'App ID', item.appId ?? ''));
      rows.add((
        zh ? 'Dock 固定' : 'Dock Pin',
        item.isPinnedToDock ? (zh ? '已固定' : 'Pinned') : (zh ? '未固定' : 'Not pinned'),
      ));
    } else if (item.mode == OmniLauncherMode.files) {
      final fp = filePreview;
      rows.add((zh ? '路径' : 'Path', item.filePath ?? ''));
      if (fp != null && fp.exists) {
        rows.add((
          zh ? '类型' : 'Kind',
          fp.isDirectory
              ? (zh ? '文件夹' : 'Directory')
              : fp.isImage
              ? (zh ? '图像' : 'Image')
              : (zh ? '文件' : 'File'),
        ));
        rows.add((zh ? '大小' : 'Size', _formatBytes(fp.sizeBytes)));
        if (fp.modified != null) {
          rows.add((
            zh ? '修改时间' : 'Modified',
            fp.modified!.toLocal().toString().split('.').first,
          ));
        }
      }
    } else if (item.mode == OmniLauncherMode.clipboard) {
      final bytes = item.metadata['byteLength'];
      final mimes = item.metadata['mimeTypes'];
      if (bytes is int) rows.add((zh ? '大小' : 'Size', _formatBytes(bytes)));
      if (mimes is List && mimes.isNotEmpty) {
        rows.add(('MIME', mimes.join(', ')));
      }
    } else if (item.mode == OmniLauncherMode.calc) {
      rows.add((zh ? '表达式' : 'Formula', item.subtitle));
      if (item.conversionBreakdown != null) {
        rows.add((zh ? '说明' : 'Detail', item.conversionBreakdown!));
      }
    } else if (item.mode == OmniLauncherMode.actions) {
      rows.add((zh ? '动作 ID' : 'Action ID', item.actionId ?? ''));
    } else if (item.mode == OmniLauncherMode.settings) {
      rows.add((zh ? '页面路由' : 'Page ID', item.settingsPageId ?? ''));
      if (item.settingsTabId != null) {
        rows.add((zh ? '子标签' : 'Tab', item.settingsTabId!));
      }
    }

    final textSnippet = item.mode == OmniLauncherMode.files
        ? (filePreview?.snippet ?? '')
        : item.mode == OmniLauncherMode.clipboard && !item.clipboardIsImage
        ? (item.metadata['preview']?.toString() ?? '')
        : '';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final r in rows)
          if (r.$2.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  SizedBox(
                    width: 68,
                    child: Text(
                      r.$1,
                      style: KitTypography.caption.copyWith(
                        fontSize: 11,
                        color: muted,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      r.$2,
                      style: KitTypography.caption.copyWith(
                        fontSize: 11.2,
                        color: ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        if (textSnippet.isNotEmpty) ...<Widget>[
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: ink.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: ink.withValues(alpha: 0.08), width: 0.7),
            ),
            child: Text(
              textSnippet,
              maxLines: 12,
              overflow: TextOverflow.ellipsis,
              style: KitTypography.caption.copyWith(
                fontSize: 11,
                height: 1.4,
                color: ink,
              ),
            ),
          ),
        ],
      ],
    );
  }

  static String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

class _PreviewActionButton extends StatelessWidget {
  const _PreviewActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.primary = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final onAccent = style.onAccent(theme);
    final ink = theme.colors.textPrimary;
    final radius = BorderRadius.circular(style.corner(8));

    return Pressable(
      onTap: onTap,
      scale: 0.96,
      shape: radius,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(
          color: primary ? accent : ink.withValues(alpha: 0.08),
          borderRadius: radius,
          border: primary
              ? null
              : Border.all(color: ink.withValues(alpha: 0.12), width: 0.7),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 13, color: primary ? onAccent : ink),
            const SizedBox(width: 5),
            Text(
              label,
              style: KitTypography.caption.copyWith(
                fontSize: 11.2,
                fontWeight: FontWeight.w600,
                color: primary ? onAccent : ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
