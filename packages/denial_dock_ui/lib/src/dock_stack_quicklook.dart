import 'dart:async';
import 'dart:convert' show utf8;
import 'dart:io';

import 'package:denial_design/glass_card.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';

import 'dock_extras.dart';
import 'dock_stack_files.dart';

const Set<String> _kImageExts = <String>{
  'png',
  'jpg',
  'jpeg',
  'webp',
  'gif',
  'bmp',
};

const Set<String> _kTextExts = <String>{
  'txt',
  'md',
  'markdown',
  'json',
  'yaml',
  'yml',
  'toml',
  'dart',
  'rs',
  'py',
  'js',
  'ts',
  'sh',
  'c',
  'h',
  'cpp',
  'css',
  'html',
  'xml',
  'log',
  'conf',
  'ini',
  'csv',
};

/// Floating macOS Quick Look preview card opened via `Space` while browsing a
/// Dock Stack (Fan, Grid, or List).
class DockStackQuickLookCard extends StatefulWidget {
  const DockStackQuickLookCard({
    required this.entry,
    required this.zh,
    required this.onOpen,
    required this.onDismiss,
    super.key,
  });

  final DockStackEntry entry;
  final bool zh;
  final VoidCallback onOpen;
  final VoidCallback onDismiss;

  @override
  State<DockStackQuickLookCard> createState() => _DockStackQuickLookCardState();
}

class _DockStackQuickLookCardState extends State<DockStackQuickLookCard> {
  String _metaLine = '';
  String? _textSnippet;
  bool _isImage = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void didUpdateWidget(covariant DockStackQuickLookCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.entry.path != widget.entry.path) {
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    final path = widget.entry.path;
    final dot = path.lastIndexOf('.');
    final ext = dot > 0 ? path.substring(dot + 1).toLowerCase() : '';
    final isImg = !widget.entry.isDirectory && _kImageExts.contains(ext);
    final isTxt = !widget.entry.isDirectory && _kTextExts.contains(ext);

    var meta = widget.entry.isDirectory
        ? (widget.zh ? '文件夹' : 'Folder')
        : (ext.isEmpty ? (widget.zh ? '文件' : 'File') : ext.toUpperCase());
    String? snippet;

    try {
      final stat = await FileStat.stat(path);
      if (stat.type != FileSystemEntityType.notFound) {
        final modified = stat.modified;
        final dateStr =
            '${modified.year}-${modified.month.toString().padLeft(2, '0')}-${modified.day.toString().padLeft(2, '0')} '
            '${modified.hour.toString().padLeft(2, '0')}:${modified.minute.toString().padLeft(2, '0')}';
        if (widget.entry.isDirectory) {
          var count = 0;
          const cap = 999;
          await for (final _
              in Directory(path).list(followLinks: false).handleError((_) {})) {
            count++;
            if (count > cap) break;
          }
          final countStr = count > cap ? '$cap+' : '$count';
          meta = widget.zh
              ? '$countStr 个项目, $dateStr'
              : '$countStr items, $dateStr';
        } else {
          meta = '${_formatBytes(stat.size)}, $dateStr';
        }
      }
      if (isTxt) {
        final raf = await File(path).open();
        try {
          final bytes = await raf.read(2048);
          snippet = utf8
              .decode(bytes, allowMalformed: true)
              .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]'), '')
              .trim();
        } finally {
          await raf.close();
        }
      }
    } on Object {
      // Best-effort metadata read.
    }

    if (!mounted || widget.entry.path != path) return;
    setState(() {
      _metaLine = meta;
      _isImage = isImg;
      _textSnippet = snippet;
      _loading = false;
    });
  }

  static String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final accent = style.accent(theme);
    final ink = theme.colors.textPrimary;
    final muted = theme.colors.textSecondary;
    final dark = theme.brightness == Brightness.dark;

    return Listener(
      behavior: HitTestBehavior.opaque,
      child: GlassCard(
        radius: style.corner(18),
        elevation: 1.35,
        fill: GlassCard.fillOf(
          theme,
          minOpacity: theme.backdropBlurEnabled ? 0.82 : 0.96,
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      widget.entry.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.text.systemBarCaption.copyWith(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: ink,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onDismiss,
                    child: Icon(Icons.close_rounded, size: 16, color: muted),
                  ),
                ],
              ),
              if (_metaLine.isNotEmpty) ...<Widget>[
                const SizedBox(height: 2),
                Text(
                  _metaLine,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.text.systemBarCaption.copyWith(
                    fontSize: 11,
                    color: muted,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              if (_loading)
                SizedBox(
                  height: 120,
                  child: Center(
                    child: Text(
                      widget.zh ? '正在加载预览...' : 'Loading preview...',
                      style: theme.text.systemBarCaption.copyWith(color: muted),
                    ),
                  ),
                )
              else if (_isImage)
                ClipRRect(
                  borderRadius: BorderRadius.circular(style.corner(10)),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 190),
                    child: Image.file(
                      File(widget.entry.path),
                      fit: BoxFit.contain,
                      cacheWidth: 480,
                      errorBuilder: (_, _, _) => const SizedBox(height: 80),
                    ),
                  ),
                )
              else if (_textSnippet != null && _textSnippet!.isNotEmpty)
                Container(
                  constraints: const BoxConstraints(maxHeight: 170),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: ink.withValues(alpha: dark ? 0.06 : 0.045),
                    borderRadius: BorderRadius.circular(style.corner(10)),
                  ),
                  child: SingleChildScrollView(
                    child: Text(
                      _textSnippet!,
                      style: theme.text.systemBarCaption.copyWith(
                        fontSize: 11.5,
                        height: 1.4,
                        color: ink,
                      ),
                    ),
                  ),
                )
              else
                Container(
                  height: 84,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: ink.withValues(alpha: dark ? 0.05 : 0.035),
                    borderRadius: BorderRadius.circular(style.corner(10)),
                  ),
                  child: Icon(
                    widget.entry.isDirectory
                        ? Icons.folder_rounded
                        : Icons.insert_drive_file_rounded,
                    size: 40,
                    color: accent,
                  ),
                ),
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: widget.onOpen,
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        decoration: BoxDecoration(
                          color: accent,
                          borderRadius: BorderRadius.circular(style.corner(8)),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          widget.zh ? '打开' : 'Open',
                          style: theme.text.systemBarCaption.copyWith(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFFFFFFFF),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        unawaited(DockExtras.revealPath(widget.entry.path));
                        widget.onDismiss();
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        decoration: BoxDecoration(
                          color: ink.withValues(alpha: dark ? 0.12 : 0.08),
                          borderRadius: BorderRadius.circular(style.corner(8)),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          widget.zh ? '在访达中显示' : 'Show in Files',
                          style: theme.text.systemBarCaption.copyWith(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: ink,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
