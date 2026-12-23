import 'dart:async';
import 'dart:io';

import 'package:denial_design/kit_icons.dart';
import 'package:denial_design/kit_l10n.dart';
import 'package:denial_design/kit_layer.dart' show closeKitPanel;
import 'package:denial_design/kit_pressable.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_design/kit_typography.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_flutter_sdk/wallpaper.dart';
import 'package:denial_services/detached_run.dart';
import 'package:denial_services/file_thumbs.dart'
    show DockStackThumbs, dockThumbsRevision;
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons;

import 'omni_launcher_models.dart';
import 'omni_launcher_sources.dart';
import 'omni_quick_look_engine.dart';

/// Shared keyboard signal for stepping PDF pages (`[` / `]`) inside the
/// active Quick Look preview pane without plumbing extra callbacks through
/// every intermediate widget.
final ValueNotifier<({int seq, int delta})> omniQuickLookPdfPageSignal =
    ValueNotifier<({int seq, int delta})>((seq: 0, delta: 0));

/// Dispatches a relative PDF page step (`-1` previous, `+1` next) to the
/// active Quick Look preview pane.
void stepQuickLookPdfPage(int delta) {
  omniQuickLookPdfPageSignal.value = (
    seq: omniQuickLookPdfPageSignal.value.seq + 1,
    delta: delta,
  );
}

/// Canvas-first macOS-grade Quick Look preview pane for the highlighted
/// [OmniLauncherEntry] (used in both Split View and Grid Quick Look overlay).
class OmniLauncherPreviewPane extends StatefulWidget {
  const OmniLauncherPreviewPane({
    required this.entry,
    required this.services,
    required this.filePreview,
    required this.onActivate,
    required this.onCopy,
    this.onReveal,
    this.onToggleDockPin,
    this.heroMaxHeight = 260.0,
    this.frameless = false,
    super.key,
  });

  final OmniLauncherEntry? entry;
  final ShellServices services;
  final OmniFilePreviewData? filePreview;
  final VoidCallback onActivate;
  final VoidCallback onCopy;
  final VoidCallback? onReveal;
  final VoidCallback? onToggleDockPin;
  final double heroMaxHeight;

  /// When `true`, omits the outer bordered card container (used inside the
  /// Grid Quick Look `GlassCard` and the Spotlight right split pane so there
  /// are never nested double borders).
  final bool frameless;

  @override
  State<OmniLauncherPreviewPane> createState() =>
      _OmniLauncherPreviewPaneState();
}

class _OmniLauncherPreviewPaneState extends State<OmniLauncherPreviewPane> {
  int _thumbRev = 0;
  int _pdfPage = 1;
  String? _pdfRenderedPath;
  bool _pdfLoading = false;
  int _pdfRenderGen = 0;
  int _lastPageSignalSeq = 0;
  bool _videoHovered = false;
  int _hoveredDirChild = -1;

  @override
  void initState() {
    super.initState();
    _lastPageSignalSeq = omniQuickLookPdfPageSignal.value.seq;
    dockThumbsRevision.addListener(_onThumbRevision);
    omniQuickLookPdfPageSignal.addListener(_onPdfPageSignal);
    _syncEntryMedia(resetPage: true);
  }

  @override
  void didUpdateWidget(covariant OmniLauncherPreviewPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldPath = oldWidget.filePreview?.path ?? oldWidget.entry?.filePath;
    final newPath = widget.filePreview?.path ?? widget.entry?.filePath;
    if (oldPath != newPath) {
      _hoveredDirChild = -1;
      _syncEntryMedia(resetPage: true);
    } else if (oldWidget.filePreview?.pdfPageCount !=
            widget.filePreview?.pdfPageCount &&
        widget.filePreview?.isPdf == true) {
      _requestPdfPage(_pdfPage);
    }
  }

  @override
  void dispose() {
    dockThumbsRevision.removeListener(_onThumbRevision);
    omniQuickLookPdfPageSignal.removeListener(_onPdfPageSignal);
    super.dispose();
  }

  void _onThumbRevision() {
    if (mounted) setState(() => _thumbRev = dockThumbsRevision.value);
  }

  void _onPdfPageSignal() {
    final sig = omniQuickLookPdfPageSignal.value;
    if (sig.seq == _lastPageSignalSeq) return;
    _lastPageSignalSeq = sig.seq;
    final fp = _matchingFilePreview();
    if (fp == null || !fp.isPdf) return;
    final maxPage = fp.pdfPageCount ?? 1;
    if (maxPage <= 1) return;
    final next = (_pdfPage + sig.delta).clamp(1, maxPage);
    if (next != _pdfPage) {
      setState(() => _pdfPage = next);
      _requestPdfPage(next);
    }
  }

  OmniFilePreviewData? _matchingFilePreview() {
    final fp = widget.filePreview;
    final expectedPath = widget.entry?.filePath;
    if (fp == null || !fp.exists) return null;
    if (expectedPath != null &&
        expectedPath.isNotEmpty &&
        fp.path != expectedPath) {
      return null;
    }
    return fp;
  }

  void _syncEntryMedia({required bool resetPage}) {
    final path = widget.filePreview?.path ?? widget.entry?.filePath;
    if (resetPage) {
      _pdfPage = 1;
      _pdfRenderedPath = null;
      _pdfLoading = false;
    }
    if (path == null || path.isEmpty) return;
    final lower = path.toLowerCase();
    if (lower.endsWith('.pdf')) {
      unawaited(DockStackThumbs.request(<String>[path]));
      _requestPdfPage(_pdfPage);
    } else if (lower.endsWith('.mp4') ||
        lower.endsWith('.mkv') ||
        lower.endsWith('.mov') ||
        lower.endsWith('.webm') ||
        lower.endsWith('.avi') ||
        lower.endsWith('.m4v')) {
      unawaited(DockStackThumbs.request(<String>[path]));
    }
  }

  void _requestPdfPage(int page) {
    final fp = _matchingFilePreview();
    final path = fp?.path ?? widget.entry?.filePath;
    if (path == null || !path.toLowerCase().endsWith('.pdf')) return;
    final gen = ++_pdfRenderGen;
    _pdfLoading = true;
    unawaited(
      renderQuickLookPdfPage(path, page: page, modified: fp?.modified).then((
        pngPath,
      ) {
        if (!mounted || gen != _pdfRenderGen) return;
        setState(() {
          _pdfLoading = false;
          if (pngPath != null) _pdfRenderedPath = pngPath;
        });
      }),
    );
  }

  void _stepPdf(int delta, int maxPage) {
    final next = (_pdfPage + delta).clamp(1, maxPage);
    if (next == _pdfPage) return;
    setState(() => _pdfPage = next);
    _requestPdfPage(next);
  }

  void _openChildPath(String path) {
    closeKitPanel();
    unawaited(
      runDetached(
        'xdg-open',
        <String>[path],
        timeout: const Duration(seconds: 4),
      ),
    );
  }

  void _revealInFileManager(String path) {
    if (widget.onReveal != null) {
      widget.onReveal!();
      return;
    }
    final isDir = FileSystemEntity.isDirectorySync(path);
    final dirPath = isDir ? path : File(path).parent.path;
    unawaited(
      runDetached(
        'xdg-open',
        <String>[dirPath],
        timeout: const Duration(seconds: 4),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final zh = kitIsChinese(context);
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    final muted = theme.colors.textSecondary;
    final accent = style.accent(theme);
    final dark = theme.brightness == Brightness.dark;
    final item = widget.entry;

    if (item == null) {
      return Center(
        child: Text(
          zh ? '选择任意条目查看快速预览' : 'Select an item for Quick Look',
          style: KitTypography.caption.copyWith(color: muted),
        ),
      );
    }

    final fp = item.mode == OmniLauncherMode.files
        ? _matchingFilePreview()
        : null;
    final subtitle = _buildCompactSubtitle(item, fp, zh);
    final showReveal =
        item.mode == OmniLauncherMode.files &&
        (item.filePath?.isNotEmpty ?? false);

    final Widget inner = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Expanded(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 140),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeOut,
            child: KeyedSubtree(
              key: ValueKey<String>('${item.id}:${fp?.path ?? ''}'),
              child: _buildCanvasArea(
                context,
                item: item,
                fp: fp,
                theme: theme,
                style: style,
                accent: accent,
                dark: dark,
                ink: ink,
                muted: muted,
                zh: zh,
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: KitTypography.title.copyWith(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: ink,
                    ),
                  ),
                  if (subtitle.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KitTypography.caption.copyWith(
                        fontSize: 11.2,
                        color: muted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 10),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                _PreviewActionButton(
                  icon: Icons.keyboard_return_rounded,
                  label: _primaryActionLabel(item, zh),
                  primary: true,
                  onTap: widget.onActivate,
                ),
                if (showReveal) ...<Widget>[
                  const SizedBox(width: 6),
                  _PreviewIconAction(
                    icon: Icons.folder_open_rounded,
                    tooltip: zh ? '在文件管理器中显示' : 'Reveal in Files',
                    onTap: () => _revealInFileManager(item.filePath!),
                  ),
                ],
                const SizedBox(width: 6),
                _PreviewIconAction(
                  icon: Icons.copy_rounded,
                  tooltip: zh ? '复制' : 'Copy',
                  onTap: widget.onCopy,
                ),
                if (item.supportsDockPin && widget.onToggleDockPin != null) ...<
                  Widget
                >[
                  const SizedBox(width: 6),
                  _PreviewIconAction(
                    icon: item.isPinnedToDock
                        ? Icons.push_pin_rounded
                        : Icons.push_pin_outlined,
                    tooltip: item.isPinnedToDock
                        ? (zh ? '取消固定 Dock' : 'Unpin Dock')
                        : (zh ? '固定到 Dock' : 'Pin to Dock'),
                    onTap: widget.onToggleDockPin!,
                  ),
                ],
              ],
            ),
          ],
        ),
      ],
    );

    if (widget.frameless) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
        child: inner,
      );
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: ink.withValues(alpha: dark ? 0.04 : 0.03),
        borderRadius: BorderRadius.circular(style.corner(14)),
        border: Border.all(color: ink.withValues(alpha: 0.075), width: 0.75),
      ),
      child: inner,
    );
  }

  String _buildCompactSubtitle(
    OmniLauncherEntry item,
    OmniFilePreviewData? fp,
    bool zh,
  ) {
    if (item.mode == OmniLauncherMode.files && fp != null) {
      return formatQuickLookSubtitle(
        path: fp.path,
        isDirectory: fp.isDirectory,
        sizeBytes: fp.sizeBytes,
        zh: zh,
        imageWidth: fp.imageWidth,
        imageHeight: fp.imageHeight,
        pdfPageCount: fp.pdfPageCount,
        mediaDurationSeconds: fp.mediaDurationSeconds,
        videoWidth: fp.videoWidth,
        videoHeight: fp.videoHeight,
        audioBitrateKbps: fp.audioBitrateKbps,
        directoryTotalCount: fp.directoryTotalCount,
        modified: fp.modified,
        homeDir: Platform.environment['HOME'],
      );
    }
    if (item.mode == OmniLauncherMode.apps) {
      final desc = item.metadata['comment']?.toString().trim() ?? '';
      if (desc.isNotEmpty) return desc;
      return item.isPinnedToDock
          ? (zh ? '应用程序，已固定在 Dock' : 'Application, pinned in Dock')
          : (zh ? '应用程序' : 'Application');
    }
    if (item.mode == OmniLauncherMode.clipboard) {
      final bytes = item.metadata['byteLength'];
      if (bytes is int && bytes > 0) {
        return zh
            ? '剪贴板条目，${formatQuickLookBytes(bytes)}'
            : 'Clipboard item, ${formatQuickLookBytes(bytes)}';
      }
      return zh ? '剪贴板条目' : 'Clipboard item';
    }
    if (item.mode == OmniLauncherMode.calc) {
      return item.conversionBreakdown ?? item.subtitle;
    }
    return item.subtitle.isNotEmpty ? item.subtitle : item.badge;
  }

  String _primaryActionLabel(OmniLauncherEntry item, bool zh) =>
      switch (item.mode) {
        OmniLauncherMode.apps => zh ? '打开' : 'Open',
        OmniLauncherMode.files => zh ? '打开' : 'Open',
        OmniLauncherMode.clipboard => zh ? '粘贴' : 'Paste',
        OmniLauncherMode.calc => zh ? '复制' : 'Copy',
        OmniLauncherMode.wallpaper => zh ? '应用' : 'Apply',
        OmniLauncherMode.settings => zh ? '打开' : 'Open',
        OmniLauncherMode.actions => zh ? '运行' : 'Run',
        OmniLauncherMode.scripts => zh ? '运行' : 'Run',
        OmniLauncherMode.all => zh ? '打开' : 'Open',
      };

  Widget _buildCanvasArea(
    BuildContext context, {
    required OmniLauncherEntry item,
    required OmniFilePreviewData? fp,
    required ShellThemeData theme,
    required KitStyle style,
    required Color accent,
    required bool dark,
    required Color ink,
    required Color muted,
    required bool zh,
  }) {
    if (item.mode == OmniLauncherMode.calc) {
      return _buildQuickLookCalcCanvas(item, theme, style, accent, dark, zh);
    }

    if (item.mode == OmniLauncherMode.wallpaper) {
      final candidate = item.metadata['candidate'];
      if (candidate is WallpaperCandidate) {
        final provider = wallpaperCandidateImageProvider(
          candidate,
          cacheHeight: 380,
        );
        if (provider != null) {
          return Center(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(style.corner(12)),
              child: Image(
                image: provider,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          );
        }
      }
    }

    if (item.mode == OmniLauncherMode.files && fp != null) {
      if (fp.isImage) {
        return _buildQuickLookImageCanvas(fp, style, dark, ink);
      }
      if (fp.isPdf) {
        return _buildPdfCanvas(fp, style, dark, ink, muted, zh);
      }
      if (fp.isVideo) {
        return _buildVideoCanvas(fp, style, dark, ink, zh);
      }
      if (fp.isAudio) {
        return _buildQuickLookAudioCanvas(
          fp,
          style,
          accent,
          dark,
          ink,
          muted,
          zh,
          widget.onActivate,
        );
      }
      if (fp.isDirectory) {
        return _buildDirectoryCanvas(fp, style, dark, ink, muted, zh);
      }
      if (fp.snippet.isNotEmpty) {
        return _buildQuickLookCodeOrTextCanvas(
          fp.snippet,
          extension: fp.lowerExtension,
          truncated: fp.snippetTruncated,
          style: style,
          dark: dark,
          ink: ink,
          muted: muted,
          zh: zh,
        );
      }
    }

    if (item.mode == OmniLauncherMode.clipboard && !item.clipboardIsImage) {
      final clipText = item.metadata['preview']?.toString() ?? item.title;
      if (clipText.isNotEmpty) {
        return _buildQuickLookCodeOrTextCanvas(
          clipText,
          extension: '.txt',
          truncated: false,
          style: style,
          dark: dark,
          ink: ink,
          muted: muted,
          zh: zh,
        );
      }
    }

    if (item.mode == OmniLauncherMode.apps && item.appId != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: const Color(0xFF000000).withValues(
                      alpha: dark ? 0.34 : 0.14,
                    ),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: widget.services.buildApplicationIcon(context, item.appId!),
            ),
            const SizedBox(height: 14),
            Text(
              item.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: KitTypography.title.copyWith(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: ink,
              ),
            ),
            if ((item.metadata['comment']?.toString().trim() ?? '').isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 5, left: 16, right: 16),
                child: Text(
                  item.metadata['comment'].toString().trim(),
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: KitTypography.caption.copyWith(
                    fontSize: 12,
                    color: muted,
                  ),
                ),
              ),
          ],
        ),
      );
    }

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: dark ? 0.18 : 0.12),
              borderRadius: BorderRadius.circular(style.corner(16)),
            ),
            child: Icon(
              kitIconForName(item.iconName),
              size: 30,
              color: accent,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            item.badge,
            style: KitTypography.caption.copyWith(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: muted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPdfCanvas(
    OmniFilePreviewData fp,
    KitStyle style,
    bool dark,
    Color ink,
    Color muted,
    bool zh,
  ) {
    final fallbackThumb = DockStackThumbs.preview(fp.path);
    final rev = DockStackThumbs.revisionFor(fp.path) + _thumbRev * 0;
    final imgPath = _pdfRenderedPath ?? fallbackThumb;
    final totalPages = fp.pdfPageCount ?? 1;

    return Container(
      decoration: BoxDecoration(
        color: dark ? const Color(0x28000000) : const Color(0x10000000),
        borderRadius: BorderRadius.circular(style.corner(12)),
        border: Border.all(color: ink.withValues(alpha: 0.08), width: 0.7),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Padding(
            padding: EdgeInsets.fromLTRB(
              10,
              10,
              10,
              totalPages > 1 ? 42 : 10,
            ),
            child: Center(
              child: imgPath != null
                  ? Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFFFFF),
                        borderRadius: BorderRadius.circular(6),
                        boxShadow: const <BoxShadow>[
                          BoxShadow(
                            color: Color(0x28000000),
                            blurRadius: 14,
                            offset: Offset(0, 4),
                          ),
                        ],
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Image.file(
                        File(imgPath),
                        key: ValueKey<String>('$imgPath#$rev#$_pdfPage'),
                        fit: BoxFit.contain,
                        cacheWidth: 960,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          Icons.picture_as_pdf_rounded,
                          size: 38,
                          color: const Color(0xFFE5484D).withValues(alpha: 0.85),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _pdfLoading
                              ? (zh ? '正在渲染 PDF 页面...' : 'Rendering PDF page...')
                              : 'PDF',
                          style: KitTypography.caption.copyWith(color: muted),
                        ),
                      ],
                    ),
            ),
          ),
          if (totalPages > 1)
            Positioned(
              left: 0,
              right: 0,
              bottom: 8,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: dark
                        ? const Color(0xCC1E2026)
                        : const Color(0xE6FFFFFF),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: ink.withValues(alpha: dark ? 0.16 : 0.10),
                      width: 0.7,
                    ),
                    boxShadow: const <BoxShadow>[
                      BoxShadow(
                        color: Color(0x24000000),
                        blurRadius: 10,
                        offset: Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      _PdfPageBtn(
                        icon: Icons.chevron_left_rounded,
                        enabled: _pdfPage > 1,
                        color: ink,
                        onTap: () => _stepPdf(-1, totalPages),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Text(
                          '$_pdfPage / $totalPages',
                          style: KitTypography.caption.copyWith(
                            fontSize: 11.2,
                            fontWeight: FontWeight.w600,
                            color: ink,
                          ),
                        ),
                      ),
                      _PdfPageBtn(
                        icon: Icons.chevron_right_rounded,
                        enabled: _pdfPage < totalPages,
                        color: ink,
                        onTap: () => _stepPdf(1, totalPages),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildVideoCanvas(
    OmniFilePreviewData fp,
    KitStyle style,
    bool dark,
    Color ink,
    bool zh,
  ) {
    final thumbPath = DockStackThumbs.preview(fp.path);
    final rev = DockStackThumbs.revisionFor(fp.path) + _thumbRev * 0;
    final dur = fp.mediaDurationSeconds != null
        ? formatMediaDuration(fp.mediaDurationSeconds!)
        : '';
    final res = fp.videoHeight != null && fp.videoHeight! > 0
        ? '${fp.videoHeight}p'
        : '';
    final badge = <String>[
      if (res.isNotEmpty) res,
      if (dur.isNotEmpty) dur,
    ].join('  ');

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _videoHovered = true),
      onExit: (_) => setState(() => _videoHovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onActivate,
        child: Container(
          decoration: BoxDecoration(
            color: const Color(0xFF121419),
            borderRadius: BorderRadius.circular(style.corner(12)),
            border: Border.all(color: ink.withValues(alpha: 0.12), width: 0.75),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              if (thumbPath != null)
                Image.file(
                  File(thumbPath),
                  key: ValueKey<String>('$thumbPath#$rev'),
                  fit: BoxFit.contain,
                  cacheWidth: 960,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                )
              else
                const Center(
                  child: Icon(
                    Icons.movie_outlined,
                    size: 42,
                    color: Color(0x66FFFFFF),
                  ),
                ),
              Center(
                child: AnimatedScale(
                  duration: const Duration(milliseconds: 140),
                  scale: _videoHovered ? 1.08 : 1.0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xB8000000),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: const Color(0x88FFFFFF),
                        width: 1.0,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        const Icon(
                          Icons.play_arrow_rounded,
                          size: 20,
                          color: Color(0xFFFFFFFF),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          zh ? '播放视频' : 'Play Video',
                          style: KitTypography.caption.copyWith(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFFFFFFFF),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (badge.isNotEmpty)
                Positioned(
                  right: 8,
                  bottom: 8,
                  child: _CanvasOverlayPill(text: badge),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDirectoryCanvas(
    OmniFilePreviewData fp,
    KitStyle style,
    bool dark,
    Color ink,
    Color muted,
    bool zh,
  ) {
    final children = fp.directoryChildren;
    return Container(
      decoration: BoxDecoration(
        color: ink.withValues(alpha: dark ? 0.045 : 0.03),
        borderRadius: BorderRadius.circular(style.corner(12)),
        border: Border.all(color: ink.withValues(alpha: 0.08), width: 0.7),
      ),
      clipBehavior: Clip.antiAlias,
      child: children.isEmpty
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const Icon(
                    Icons.folder_outlined,
                    size: 38,
                    color: Color(0xFF4AA3FF),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    zh ? '空文件夹' : 'Empty Folder',
                    style: KitTypography.caption.copyWith(color: muted),
                  ),
                ],
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
              itemCount: children.length,
              itemBuilder: (context, index) {
                final child = children[index];
                final hovered = _hoveredDirChild == index;
                final iconMeta = _quickLookDirectoryChildIcon(child);
                return MouseRegion(
                  cursor: SystemMouseCursors.click,
                  onEnter: (_) => setState(() => _hoveredDirChild = index),
                  onExit: (_) {
                    if (_hoveredDirChild == index) {
                      setState(() => _hoveredDirChild = -1);
                    }
                  },
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _openChildPath(child.path),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 5.5,
                      ),
                      decoration: BoxDecoration(
                        color: hovered
                            ? ink.withValues(alpha: dark ? 0.09 : 0.06)
                            : const Color(0x00000000),
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Row(
                        children: <Widget>[
                          Icon(iconMeta.icon, size: 15, color: iconMeta.color),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              child.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: KitTypography.caption.copyWith(
                                fontSize: 12,
                                color: ink,
                              ),
                            ),
                          ),
                          if (!child.isDir && child.sizeBytes > 0) ...<Widget>[
                            const SizedBox(width: 8),
                            Text(
                              formatQuickLookBytes(child.sizeBytes),
                              style: KitTypography.caption.copyWith(
                                fontSize: 10.8,
                                color: muted,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}

Widget _buildQuickLookCalcCanvas(
  OmniLauncherEntry item,
  ShellThemeData theme,
  KitStyle style,
  Color accent,
  bool dark,
  bool zh,
) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
    alignment: Alignment.centerLeft,
    decoration: BoxDecoration(
      color: accent.withValues(alpha: dark ? 0.15 : 0.09),
      borderRadius: BorderRadius.circular(style.corner(14)),
      border: Border.all(color: accent.withValues(alpha: 0.28), width: 0.8),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (item.subtitle.isNotEmpty)
          Text(
            item.subtitle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: KitTypography.caption.copyWith(
              fontSize: 13,
              color: theme.colors.textSecondary,
            ),
          ),
        const SizedBox(height: 6),
        Text(
          item.mathResult ?? item.title,
          style: KitTypography.display.copyWith(
            fontSize: 36,
            fontWeight: FontWeight.w700,
            color: accent,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          zh ? '按 Enter 复制结果' : 'Press Enter to copy result',
          style: KitTypography.caption.copyWith(
            fontSize: 11.5,
            color: theme.colors.textSecondary,
          ),
        ),
      ],
    ),
  );
}

Widget _buildQuickLookImageCanvas(
  OmniFilePreviewData fp,
  KitStyle style,
  bool dark,
  Color ink,
) {
  final radius = BorderRadius.circular(style.corner(12));
  Widget img = Image.file(
    File(fp.path),
    fit: BoxFit.contain,
    cacheWidth: 960,
    frameBuilder: (context, child, frame, wasSync) {
      if (wasSync || frame != null) return child;
      return Container(
        color: ink.withValues(alpha: dark ? 0.06 : 0.04),
        alignment: Alignment.center,
        child: Icon(
          Icons.image_outlined,
          size: 32,
          color: ink.withValues(alpha: 0.25),
        ),
      );
    },
    errorBuilder: (_, _, _) => Center(
      child: Icon(
        Icons.broken_image_outlined,
        size: 32,
        color: ink.withValues(alpha: 0.35),
      ),
    ),
  );
  if (fp.mayHaveTransparency) {
    img = CustomPaint(
      painter: _CheckerboardPainter(dark: dark),
      child: img,
    );
  }
  return Container(
    decoration: BoxDecoration(
      color: dark ? const Color(0x28000000) : const Color(0x14000000),
      borderRadius: radius,
      border: Border.all(color: ink.withValues(alpha: 0.08), width: 0.7),
    ),
    clipBehavior: Clip.antiAlias,
    alignment: Alignment.center,
    child: Stack(
      fit: StackFit.expand,
      children: <Widget>[
        Center(child: ClipRRect(borderRadius: radius, child: img)),
        if (fp.imageWidth != null && fp.imageHeight != null)
          Positioned(
            right: 8,
            bottom: 8,
            child: _CanvasOverlayPill(
              text: '${fp.imageWidth} × ${fp.imageHeight}',
            ),
          ),
      ],
    ),
  );
}

Widget _buildQuickLookAudioCanvas(
  OmniFilePreviewData fp,
  KitStyle style,
  Color accent,
  bool dark,
  Color ink,
  Color muted,
  bool zh,
  VoidCallback onActivate,
) {
  final dur = fp.mediaDurationSeconds != null
      ? formatMediaDuration(fp.mediaDurationSeconds!)
      : '';
  final meta = <String>[
    if (fp.mediaArtist.isNotEmpty) fp.mediaArtist,
    if (fp.mediaAlbum.isNotEmpty) fp.mediaAlbum,
  ].join(' - ');
  final spec = <String>[
    if (dur.isNotEmpty) dur,
    if (fp.audioBitrateKbps != null && fp.audioBitrateKbps! > 0)
      '${fp.audioBitrateKbps} kbps',
  ].join('  ');

  return Center(
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onActivate,
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: accent.withValues(alpha: dark ? 0.14 : 0.08),
          borderRadius: BorderRadius.circular(style.corner(14)),
          border: Border.all(color: accent.withValues(alpha: 0.24)),
        ),
        child: Row(
          children: <Widget>[
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: dark ? 0.26 : 0.16),
                borderRadius: BorderRadius.circular(style.corner(12)),
              ),
              child: Icon(Icons.music_note_rounded, size: 30, color: accent),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    fp.path.split('/').last,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: KitTypography.title.copyWith(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: ink,
                    ),
                  ),
                  if (meta.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 3),
                    Text(
                      meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KitTypography.caption.copyWith(
                        fontSize: 11.8,
                        color: muted,
                      ),
                    ),
                  ],
                  if (spec.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 6),
                    Text(
                      spec,
                      style: KitTypography.caption.copyWith(
                        fontSize: 11.2,
                        fontWeight: FontWeight.w600,
                        color: accent,
                      ),
                    ),
                  ] else ...<Widget>[
                    const SizedBox(height: 6),
                    Text(
                      zh ? '点击播放音频' : 'Click to play audio',
                      style: KitTypography.caption.copyWith(
                        fontSize: 11.2,
                        color: muted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

({IconData icon, Color color}) _quickLookDirectoryChildIcon(
  OmniDirectoryPreviewChild child,
) {
  if (child.isDir) {
    return (icon: Icons.folder_rounded, color: const Color(0xFF4AA3FF));
  }
  final lower = child.name.toLowerCase();
  if (lower.endsWith('.pdf')) {
    return (
      icon: Icons.picture_as_pdf_rounded,
      color: const Color(0xFFE5484D),
    );
  }
  if (lower.endsWith('.png') ||
      lower.endsWith('.jpg') ||
      lower.endsWith('.jpeg') ||
      lower.endsWith('.webp') ||
      lower.endsWith('.gif')) {
    return (icon: Icons.image_outlined, color: const Color(0xFFAF52DE));
  }
  if (lower.endsWith('.mp4') ||
      lower.endsWith('.mkv') ||
      lower.endsWith('.mov') ||
      lower.endsWith('.webm')) {
    return (icon: Icons.movie_outlined, color: const Color(0xFFFF9500));
  }
  if (lower.endsWith('.mp3') ||
      lower.endsWith('.flac') ||
      lower.endsWith('.wav') ||
      lower.endsWith('.ogg')) {
    return (icon: Icons.audiotrack_rounded, color: const Color(0xFFFF2D55));
  }
  if (lower.endsWith('.zip') ||
      lower.endsWith('.tar') ||
      lower.endsWith('.gz') ||
      lower.endsWith('.zst') ||
      lower.endsWith('.7z')) {
    return (
      icon: Icons.folder_zip_outlined,
      color: const Color(0xFFD99B26),
    );
  }
  final dot = lower.lastIndexOf('.');
  if (dot > 0 && isQuickLookCodeExtension(lower.substring(dot))) {
    return (icon: Icons.code_rounded, color: const Color(0xFF32ADE6));
  }
  return (
    icon: Icons.insert_drive_file_outlined,
    color: const Color(0xFF8E95A2),
  );
}

Widget _buildQuickLookCodeOrTextCanvas(
  String text, {
  required String extension,
  required bool truncated,
  required KitStyle style,
  required bool dark,
  required Color ink,
  required Color muted,
  required bool zh,
}) {
  final lines = tokenizeQuickLookText(text, extension: extension);
  final isCodeOrDiff = isQuickLookCodeExtension(extension);
  final isDiff = extension == '.patch' || extension == '.diff';
  final showLineNumbers =
      isCodeOrDiff && extension != '.md' && extension != '.markdown';
  final baseStyle = TextStyle(
    fontFamily: isCodeOrDiff ? 'JetBrains Mono' : style.fontFamily,
    fontFamilyFallback: const <String>[
      'Fira Code',
      'Noto Sans Mono',
      'DejaVu Sans Mono',
      'monospace',
      'Source Han Sans CN',
    ],
    fontSize: isCodeOrDiff ? 11.3 : 11.8,
    height: 1.46,
    color: ink,
    decoration: TextDecoration.none,
  );

  Color tokenColor(OmniQuickLookTokenKind kind) => switch (kind) {
    OmniQuickLookTokenKind.plain => ink,
    OmniQuickLookTokenKind.comment =>
      dark ? const Color(0xFF7D8596) : const Color(0xFF6E7781),
    OmniQuickLookTokenKind.keyword =>
      dark ? const Color(0xFFFF7AB2) : const Color(0xFFAF00DB),
    OmniQuickLookTokenKind.string =>
      dark ? const Color(0xFFFF8170) : const Color(0xFFC41A16),
    OmniQuickLookTokenKind.number =>
      dark ? const Color(0xFFD9C97C) : const Color(0xFF1C00CF),
    OmniQuickLookTokenKind.typeOrKey =>
      dark ? const Color(0xFF6BDFFF) : const Color(0xFF0B4F79),
    OmniQuickLookTokenKind.diffAdd =>
      dark ? const Color(0xFF56D364) : const Color(0xFF116329),
    OmniQuickLookTokenKind.diffRemove =>
      dark ? const Color(0xFFFF7B72) : const Color(0xFF82071E),
    OmniQuickLookTokenKind.diffHunk =>
      dark ? const Color(0xFF79C0FF) : const Color(0xFF0550AE),
    OmniQuickLookTokenKind.mdHeading => ink,
    OmniQuickLookTokenKind.mdCode =>
      dark ? const Color(0xFF79C0FF) : const Color(0xFF0550AE),
    OmniQuickLookTokenKind.mdBullet => ink,
  };

  Color? lineBg(OmniQuickLookTokenKind kind) => switch (kind) {
    OmniQuickLookTokenKind.diffAdd =>
      dark ? const Color(0x262EA043) : const Color(0x222DA44E),
    OmniQuickLookTokenKind.diffRemove =>
      dark ? const Color(0x26F85149) : const Color(0x22CF222E),
    OmniQuickLookTokenKind.diffHunk =>
      dark ? const Color(0x22388BFD) : const Color(0x180969DA),
    OmniQuickLookTokenKind.mdCode =>
      dark ? const Color(0x16FFFFFF) : const Color(0x0C000000),
    _ => null,
  };

  return Container(
    decoration: BoxDecoration(
      color: dark ? const Color(0x5212141A) : const Color(0x88FFFFFF),
      borderRadius: BorderRadius.circular(style.corner(12)),
      border: Border.all(color: ink.withValues(alpha: 0.08), width: 0.7),
    ),
    clipBehavior: Clip.antiAlias,
    child: ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: lines.length + (truncated ? 1 : 0),
      itemBuilder: (context, idx) {
        if (idx >= lines.length) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
            child: Text(
              zh
                  ? '仅预览前 32 KB，按 Enter 打开完整文件'
                  : 'Showing first 32 KB, press Enter to open full file',
              style: KitTypography.caption.copyWith(
                fontSize: 10.5,
                color: muted,
              ),
            ),
          );
        }
        final line = lines[idx];
        final bg = lineBg(line.lineKind);
        final isHeading = line.lineKind == OmniQuickLookTokenKind.mdHeading;
        return Container(
          color: bg,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0.5),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (showLineNumbers && !isDiff)
                SizedBox(
                  width: 28,
                  child: Text(
                    '${line.number}',
                    textAlign: TextAlign.right,
                    style: baseStyle.copyWith(
                      fontSize: 10.2,
                      color: muted.withValues(alpha: 0.55),
                    ),
                  ),
                ),
              if (showLineNumbers && !isDiff) const SizedBox(width: 10),
              Expanded(
                child: RichText(
                  softWrap: true,
                  text: TextSpan(
                    style: isHeading
                        ? baseStyle.copyWith(
                            fontSize: 13.0,
                            fontWeight: FontWeight.w700,
                          )
                        : baseStyle,
                    children: <InlineSpan>[
                      for (final sp in line.spans)
                        TextSpan(
                          text: sp.text,
                          style: sp.kind == OmniQuickLookTokenKind.plain
                              ? null
                              : TextStyle(
                                  color: tokenColor(sp.kind),
                                  fontWeight:
                                      sp.kind ==
                                              OmniQuickLookTokenKind.keyword ||
                                          sp.kind ==
                                              OmniQuickLookTokenKind.mdHeading
                                      ? FontWeight.w600
                                      : null,
                                ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}

class _CheckerboardPainter extends CustomPainter {
  const _CheckerboardPainter({required this.dark});

  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    const cell = 8.0;
    final p1 = Paint()
      ..color = dark ? const Color(0xFF262930) : const Color(0xFFE8EBF0);
    final p2 = Paint()
      ..color = dark ? const Color(0xFF1D1F25) : const Color(0xFFF6F7FA);
    canvas.drawRect(Offset.zero & size, p1);
    final cols = (size.width / cell).ceil();
    final rows = (size.height / cell).ceil();
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        if ((r + c).isOdd) {
          canvas.drawRect(Rect.fromLTWH(c * cell, r * cell, cell, cell), p2);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_CheckerboardPainter oldDelegate) =>
      oldDelegate.dark != dark;
}

class _CanvasOverlayPill extends StatelessWidget {
  const _CanvasOverlayPill({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xB3000000),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: KitTypography.caption.copyWith(
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          color: const Color(0xFFFFFFFF),
        ),
      ),
    );
  }
}

class _PdfPageBtn extends StatelessWidget {
  const _PdfPageBtn({
    required this.icon,
    required this.enabled,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final bool enabled;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: enabled ? onTap : null,
      child: Opacity(
        opacity: enabled ? 1.0 : 0.28,
        child: SizedBox(
          width: 24,
          height: 24,
          child: Icon(icon, size: 17, color: color),
        ),
      ),
    );
  }
}

class _PreviewIconAction extends StatelessWidget {
  const _PreviewIconAction({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = KitStyle.of(context);
    final ink = theme.colors.textPrimary;
    final radius = BorderRadius.circular(style.corner(8));
    return Semantics(
      label: tooltip,
      button: true,
      child: Pressable(
        onTap: onTap,
        scale: 0.95,
        shape: radius,
        child: Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: ink.withValues(alpha: 0.08),
            borderRadius: radius,
            border: Border.all(color: ink.withValues(alpha: 0.10), width: 0.7),
          ),
          alignment: Alignment.center,
          child: Icon(icon, size: 14.5, color: ink),
        ),
      ),
    );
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
        height: 28,
        padding: const EdgeInsets.symmetric(horizontal: 10),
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
            Icon(icon, size: 13.5, color: primary ? onAccent : ink),
            const SizedBox(width: 4),
            Text(
              label,
              style: KitTypography.caption.copyWith(
                fontSize: 11.4,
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
