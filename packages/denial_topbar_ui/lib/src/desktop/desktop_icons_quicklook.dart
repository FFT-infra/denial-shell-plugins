/// Shell-native Quick Look dialog hosted in Denial's topmost `showKitDialog`
/// overlay layer (never occluded by desktop widgets or windows).
///
/// Triggered via `Space` or the item context menu. Reads at most 32 KB
/// asynchronously for text previews and decodes raster images with bounded
/// `cacheWidth` + safe `errorBuilder` fallback.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:denial_design/kit_layer.dart'
    show closeKitDialog, isKitDialogOpen, showKitDialog;
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_presets.dart' show kitPreset;
import 'package:denial_services/desktop_file_actions.dart'
    show
        DesktopItemInspection,
        archiveExtensionOf,
        inspectDesktopItemDetails,
        listArchivePreviewEntries,
        renderPdfFirstPagePreview;
import 'package:denial_services/desktop_files_service.dart';
import 'package:material_ui/material_ui.dart' show Colors, Icons;
import 'package:flutter/services.dart' show KeyDownEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show WidgetRef;

import 'desktop_icons_prefs.dart' show desktopDialogRadiusForPreset;

const String kDesktopQuickLookDialogKey = 'denial_shell.desktop_quicklook';

/// Opens (or toggles closed) the native top-layer Quick Look dialog for [item],
/// optionally allowing arrow-key navigation across [allItems].
void toggleDesktopQuickLookDialog({
  required WidgetRef ref,
  required DesktopFileItem item,
  required bool zh,
  required void Function(DesktopFileItem item) onOpen,
  List<DesktopFileItem> allItems = const <DesktopFileItem>[],
  ValueChanged<DesktopFileItem>? onSelectItem,
}) {
  if (isKitDialogOpen(kDesktopQuickLookDialogKey)) {
    closeKitDialog(kDesktopQuickLookDialogKey);
    return;
  }
  final navigable = allItems.isNotEmpty ? allItems : <DesktopFileItem>[item];
  showKitDialog(
    ref: ref,
    keyName: kDesktopQuickLookDialogKey,
    debugLabel: 'denial_shell.desktop.quicklook',
    width: 640,
    radius: desktopDialogRadiusForPreset(kitPreset.value, base: 22),
    closeOpenPanel: true,
    builder: (context, close) => DesktopQuickLookCard(
      initialItem: item,
      allItems: navigable,
      zh: zh,
      onOpen: (active) {
        close();
        onOpen(active);
      },
      onReveal: (active) {
        close();
        unawaited(
          shellDesktopFilesService.showInFileManager(<String>[active.path]),
        );
      },
      onSelectItem: onSelectItem,
      onClose: close,
    ),
  );
}

const Set<String> _qlImageExts = <String>{
  'png',
  'jpg',
  'jpeg',
  'webp',
  'gif',
  'bmp',
};

const Set<String> _qlTextExts = <String>{
  'txt',
  'md',
  'markdown',
  'json',
  'yaml',
  'yml',
  'toml',
  'xml',
  'html',
  'css',
  'js',
  'ts',
  'dart',
  'py',
  'rs',
  'c',
  'cpp',
  'h',
  'sh',
  'ini',
  'conf',
  'cfg',
  'log',
  'desktop',
  'csv',
};

/// Content card rendered inside [showKitDialog] for Quick Look preview.
class DesktopQuickLookCard extends StatefulWidget {
  const DesktopQuickLookCard({
    required this.initialItem,
    required this.allItems,
    required this.zh,
    required this.onOpen,
    required this.onReveal,
    required this.onClose,
    this.onSelectItem,
    super.key,
  });

  final DesktopFileItem initialItem;
  final List<DesktopFileItem> allItems;
  final bool zh;
  final ValueChanged<DesktopFileItem> onOpen;
  final ValueChanged<DesktopFileItem> onReveal;
  final ValueChanged<DesktopFileItem>? onSelectItem;
  final VoidCallback onClose;

  @override
  State<DesktopQuickLookCard> createState() => _DesktopQuickLookCardState();
}

class _DesktopQuickLookCardState extends State<DesktopQuickLookCard> {
  late int _index;
  String? _textPreview;
  bool _loadingText = false;
  DesktopItemInspection? _dirInspection;
  List<String>? _archiveEntries;
  String? _pdfPreviewPath;

  DesktopFileItem get _item => widget.allItems[_index];

  @override
  void initState() {
    super.initState();
    final found = widget.allItems.indexWhere(
      (e) => e.id == widget.initialItem.id,
    );
    _index = found >= 0 ? found : 0;
    _loadCurrentPreview();
  }

  void _step(int delta) {
    if (widget.allItems.length <= 1) return;
    final next = (_index + delta) % widget.allItems.length;
    final resolved = next < 0 ? next + widget.allItems.length : next;
    if (resolved == _index) return;
    setState(() {
      _index = resolved;
      _textPreview = null;
      _loadingText = false;
      _dirInspection = null;
      _archiveEntries = null;
      _pdfPreviewPath = null;
    });
    widget.onSelectItem?.call(_item);
    _loadCurrentPreview();
  }

  void _loadCurrentPreview() {
    final item = _item;
    if (item.isDirectory && item.path.startsWith('/')) {
      unawaited(_readDirPreview(item.path));
      return;
    }
    if (item.isVirtual) return;
    if (archiveExtensionOf(item.name) != null && item.path.startsWith('/')) {
      _loadingText = true;
      unawaited(_readArchivePreview(item.path));
      return;
    }
    if (item.extension == 'pdf' &&
        (item.thumbnailPath == null || item.thumbnailPath!.isEmpty) &&
        item.path.startsWith('/')) {
      _loadingText = true;
      unawaited(_readPdfPreview(item.path, item.modifiedMs));
      return;
    }
    if (!_qlTextExts.contains(item.extension)) return;
    _loadingText = true;
    unawaited(_readTextSample(item.path));
  }

  Future<void> _readArchivePreview(String path) async {
    final entries = await listArchivePreviewEntries(path);
    if (mounted && _item.path == path) {
      setState(() {
        _archiveEntries = entries;
        _loadingText = false;
      });
    }
  }

  Future<void> _readPdfPreview(String path, int modifiedMs) async {
    final png = await renderPdfFirstPagePreview(path, modifiedMs: modifiedMs);
    if (mounted && _item.path == path) {
      setState(() {
        _pdfPreviewPath = png;
        _loadingText = false;
      });
    }
  }

  Future<void> _readDirPreview(String path) async {
    final info = await inspectDesktopItemDetails(path);
    if (mounted && _item.path == path) {
      setState(() => _dirInspection = info);
    }
  }

  Future<void> _readTextSample(String path) async {
    try {
      final bytes = <int>[];
      await for (final chunk in File(path).openRead(0, 32 * 1024)) {
        bytes.addAll(chunk);
        if (bytes.length >= 32 * 1024) break;
      }
      final text = utf8.decode(bytes, allowMalformed: true);
      if (mounted && _item.path == path) {
        setState(() {
          _textPreview = text;
          _loadingText = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingText = false);
    }
  }

  static String _formatSize(int bytes) {
    if (bytes <= 0) return '0 B';
    const units = <String>['B', 'KB', 'MB', 'GB', 'TB'];
    var v = bytes.toDouble();
    var i = 0;
    while (v >= 1024 && i < units.length - 1) {
      v /= 1024;
      i++;
    }
    return i == 0 ? '$bytes B' : '${v.toStringAsFixed(1)} ${units[i]}';
  }

  static String _formatTime(int ms) {
    if (ms <= 0) return '-';
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final item = _item;
    final zh = widget.zh;
    final theme = ShellTheme.of(context);
    final accent = KitStyle.of(context).accent(theme);
    final isDark = theme.brightness == Brightness.dark;
    final fg = isDark ? Colors.white : const Color(0xFF141821);
    final muted = isDark ? const Color(0x99FFFFFF) : const Color(0x8C141821);
    final border = isDark ? const Color(0x22FFFFFF) : const Color(0x1F000000);
    final isDirectImage =
        !item.isVirtual &&
        !item.isDirectory &&
        _qlImageExts.contains(item.extension);
    final previewImagePath = isDirectImage
        ? item.path
        : (!item.isVirtual &&
                  !item.isDirectory &&
                  item.thumbnailPath != null &&
                  item.thumbnailPath!.isNotEmpty
              ? item.thumbnailPath
              : _pdfPreviewPath);
    final canStep = widget.allItems.length > 1;

    return Focus(
      autofocus: true,
      onKeyEvent: (_, ev) {
        if (ev is KeyDownEvent) {
          final k = ev.logicalKey;
          if (k == LogicalKeyboardKey.space || k == LogicalKeyboardKey.escape) {
            widget.onClose();
            return KeyEventResult.handled;
          }
          if (k == LogicalKeyboardKey.arrowRight ||
              k == LogicalKeyboardKey.arrowDown) {
            _step(1);
            return KeyEventResult.handled;
          }
          if (k == LogicalKeyboardKey.arrowLeft ||
              k == LogicalKeyboardKey.arrowUp) {
            _step(-1);
            return KeyEventResult.handled;
          }
        }
        return KeyEventResult.ignored;
      },
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 520),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Container(
              height: 46,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: border, width: 1)),
              ),
              child: Row(
                children: <Widget>[
                  if (canStep) ...<Widget>[
                    _StepChevronBtn(
                      icon: Icons.chevron_left_rounded,
                      color: muted,
                      onTap: () => _step(-1),
                    ),
                    _StepChevronBtn(
                      icon: Icons.chevron_right_rounded,
                      color: muted,
                      onTap: () => _step(1),
                    ),
                    const SizedBox(width: 6),
                  ],
                  Expanded(
                    child: Text(
                      item.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: fg,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                  _QuickLookBtn(
                    label: zh ? '打开' : 'Open',
                    accent: accent,
                    primary: true,
                    isDark: isDark,
                    onTap: () => widget.onOpen(item),
                  ),
                  const SizedBox(width: 8),
                  if (!item.isVirtual) ...<Widget>[
                    _QuickLookBtn(
                      label: zh ? '在文件管理器中显示' : 'Show in Files',
                      accent: accent,
                      isDark: isDark,
                      onTap: () => widget.onReveal(item),
                    ),
                    const SizedBox(width: 8),
                  ],
                  GestureDetector(
                    onTap: widget.onClose,
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Icon(Icons.close_rounded, size: 18, color: muted),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Flexible(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: previewImagePath != null
                    ? Center(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.file(
                            File(previewImagePath),
                            key: ValueKey<String>(
                              '$previewImagePath:${item.modifiedMs}',
                            ),
                            cacheWidth: 1100,
                            fit: BoxFit.contain,
                            filterQuality: FilterQuality.medium,
                            errorBuilder: (_, _, _) => _MetadataSummary(
                              item: item,
                              zh: zh,
                              fg: fg,
                              muted: muted,
                              sizeLabel: _formatSize(item.sizeBytes),
                              timeLabel: _formatTime(item.modifiedMs),
                            ),
                          ),
                        ),
                      )
                    : _textPreview != null
                    ? Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0x550B0E15)
                              : const Color(0x14000000),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: border),
                        ),
                        child: SingleChildScrollView(
                          child: Text(
                            _textPreview!,
                            style: TextStyle(
                              color: fg,
                              fontFamily: 'monospace',
                              fontSize: 12,
                              height: 1.4,
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ),
                      )
                    : _loadingText
                    ? Center(
                        child: Text(
                          '...',
                          style: TextStyle(
                            color: muted,
                            fontSize: 14,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      )
                    : (_archiveEntries != null && _archiveEntries!.isNotEmpty)
                    ? _ArchivePreviewSummary(
                        entries: _archiveEntries!,
                        zh: zh,
                        fg: fg,
                        muted: muted,
                        border: border,
                      )
                    : (item.isDirectory && _dirInspection != null)
                    ? _DirectoryPreviewSummary(
                        item: item,
                        inspection: _dirInspection!,
                        zh: zh,
                        fg: fg,
                        muted: muted,
                        border: border,
                      )
                    : _MetadataSummary(
                        item: item,
                        zh: zh,
                        fg: fg,
                        muted: muted,
                        sizeLabel: _formatSize(item.sizeBytes),
                        timeLabel: _formatTime(item.modifiedMs),
                      ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: border, width: 1)),
              ),
              child: Text(
                canStep
                    ? '${_index + 1}/${widget.allItems.length}  |  ${item.path}  |  ${_formatSize(_dirInspection?.totalBytes ?? item.sizeBytes)}  |  ${_formatTime(item.modifiedMs)}'
                    : '${item.path}  |  ${_formatSize(_dirInspection?.totalBytes ?? item.sizeBytes)}  |  ${_formatTime(item.modifiedMs)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: muted,
                  fontSize: 11,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StepChevronBtn extends StatelessWidget {
  const _StepChevronBtn({
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.click,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
        child: Icon(icon, size: 19, color: color),
      ),
    ),
  );
}

class _ArchivePreviewSummary extends StatelessWidget {
  const _ArchivePreviewSummary({
    required this.entries,
    required this.zh,
    required this.fg,
    required this.muted,
    required this.border,
  });

  final List<String> entries;
  final bool zh;
  final Color fg;
  final Color muted;
  final Color border;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: border.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            zh
                ? '压缩包内容 (显示前 ${entries.length} 项)'
                : 'Archive Contents (showing ${entries.length} entries)',
            style: TextStyle(
              color: muted,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              decoration: TextDecoration.none,
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ListView.builder(
              itemCount: entries.length,
              itemBuilder: (_, idx) {
                final e = entries[idx];
                final isDir = e.endsWith('/');
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2.5),
                  child: Row(
                    children: <Widget>[
                      Icon(
                        isDir
                            ? Icons.folder_outlined
                            : Icons.insert_drive_file_outlined,
                        size: 14,
                        color: muted,
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          e,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: fg,
                            fontSize: 12,
                            fontFamily: 'monospace',
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _DirectoryPreviewSummary extends StatelessWidget {
  const _DirectoryPreviewSummary({
    required this.item,
    required this.inspection,
    required this.zh,
    required this.fg,
    required this.muted,
    required this.border,
  });

  final DesktopFileItem item;
  final DesktopItemInspection inspection;
  final bool zh;
  final Color fg;
  final Color muted;
  final Color border;

  @override
  Widget build(BuildContext context) {
    final entries = inspection.previewEntries;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Icon(Icons.folder_rounded, size: 40, color: muted),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    item.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: fg,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      decoration: TextDecoration.none,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    zh
                        ? '${inspection.itemCount} 个项目'
                        : '${inspection.itemCount} items',
                    style: TextStyle(
                      color: muted,
                      fontSize: 12,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (entries.isNotEmpty) ...<Widget>[
          const SizedBox(height: 12),
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: border),
              ),
              child: ListView(
                shrinkWrap: true,
                children: <Widget>[
                  for (final e in entries)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        children: <Widget>[
                          Icon(
                            e.isDir
                                ? Icons.folder_outlined
                                : Icons.description_outlined,
                            size: 15,
                            color: muted,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              e.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: fg,
                                fontSize: 12.5,
                                decoration: TextDecoration.none,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _QuickLookBtn extends StatelessWidget {
  const _QuickLookBtn({
    required this.label,
    required this.accent,
    required this.isDark,
    required this.onTap,
    this.primary = false,
  });

  final String label;
  final Color accent;
  final bool isDark;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: primary
                ? accent
                : (isDark ? const Color(0x26FFFFFF) : const Color(0x18000000)),
            borderRadius: BorderRadius.circular(7),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: primary
                  ? Colors.white
                  : (isDark ? Colors.white : const Color(0xFF141821)),
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              decoration: TextDecoration.none,
            ),
          ),
        ),
      ),
    );
  }
}

class _MetadataSummary extends StatelessWidget {
  const _MetadataSummary({
    required this.item,
    required this.zh,
    required this.fg,
    required this.muted,
    required this.sizeLabel,
    required this.timeLabel,
  });

  final DesktopFileItem item;
  final bool zh;
  final Color fg;
  final Color muted;
  final String sizeLabel;
  final String timeLabel;

  @override
  Widget build(BuildContext context) {
    final kindLabel = switch (item.kind) {
      DesktopItemKind.directory => zh ? '文件夹' : 'Folder',
      DesktopItemKind.desktopEntry => zh ? '应用快捷方式' : 'Application Shortcut',
      DesktopItemKind.symlink => zh ? '符号链接' : 'Symbolic Link',
      DesktopItemKind.virtualHome => zh ? '主目录' : 'Home Directory',
      DesktopItemKind.virtualTrash => zh ? '废纸篓' : 'Trash',
      DesktopItemKind.virtualVolume => zh ? '外部卷' : 'Removable Volume',
      DesktopItemKind.file =>
        item.extension.isEmpty
            ? (zh ? '文件' : 'File')
            : item.extension.toUpperCase(),
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Icon(
          item.isDirectory
              ? Icons.folder_rounded
              : Icons.insert_drive_file_rounded,
          size: 64,
          color: muted,
        ),
        const SizedBox(height: 12),
        Text(
          item.displayName,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: fg,
            fontSize: 16,
            fontWeight: FontWeight.w600,
            decoration: TextDecoration.none,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '$kindLabel, $sizeLabel',
          style: TextStyle(
            color: muted,
            fontSize: 12.5,
            decoration: TextDecoration.none,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '${zh ? '修改时间' : 'Modified'}: $timeLabel',
          style: TextStyle(
            color: muted,
            fontSize: 11.5,
            decoration: TextDecoration.none,
          ),
        ),
      ],
    );
  }
}
