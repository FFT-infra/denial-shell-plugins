import 'dart:async' show unawaited;
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:denial_design/kit_glass.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/material.dart';

import 'dock_look_style.dart';
import 'dock_mac_icons.dart' show DockFolderIcon;
import 'dock_menu.dart';
import 'dock_mime_icons.dart';
import 'dock_settings.dart' show DockStackSortMode;
import 'dock_stack_fan.dart';
import 'dock_stack_files.dart';
import 'dock_stack_layout.dart';
import 'dock_stack_style.dart';
import 'dock_stack_thumbs.dart';
import 'dock_text_thumb.dart';
import 'dock_text_thumb_card.dart';

/// One fan row: the file's name on a pill and its preview beside it, which is
/// the shape a macOS stack draws.
class DockStackRowTile extends StatelessWidget {
  const DockStackRowTile({
    required this.row,
    required this.theme,
    required this.hover,
    required this.tilt,
    this.label = 1,
    this.cardOpacity = 1,
    this.labelOpacity = 1,
    this.dropTarget = false,
    this.iconLeading = false,
    super.key,
  });

  final DockStackRow row;
  final ShellThemeData theme;

  /// How far the row is lit, from zero to one: the pointer or the keyboard
  /// selection is on it.
  final double hover;
  final bool dropTarget;

  /// How much of the name plate is shown (drives pill scale-out).
  final double label;

  /// Card & label opacities kept separate from ancestor `Opacity` layers so
  /// Liquid Glass pill blur never flashes or cuts off mid-flight.
  final double cardOpacity;
  final double labelOpacity;

  /// A left-leaning fan keeps its previews on the left, so the card leads.
  final bool iconLeading;

  /// The row's turn, in radians.
  final double tilt;

  @override
  Widget build(BuildContext context) {
    final colours = dockStackPlateColours(context, theme, hover);
    final rawCard = row.entry == null
        ? _openMark(colours)
        : cardOpacity < 0.999
        ? Opacity(opacity: cardOpacity.clamp(0.0, 1.0), child: _previewCard())
        : _previewCard();
    final name = _labelPill(colours);
    final body = Align(
      alignment: iconLeading ? Alignment.centerLeft : Alignment.centerRight,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: iconLeading
            ? <Widget>[
                rawCard,
                const SizedBox(width: DockStackFan.thumbGap),
                name,
              ]
            : <Widget>[
                name,
                const SizedBox(width: DockStackFan.thumbGap),
                rawCard,
              ],
      ),
    );
    return Transform.rotate(
      angle: tilt,
      alignment: iconLeading ? Alignment.centerLeft : Alignment.centerRight,
      child: body,
    );
  }

  /// Wraps a pill or circular button in true Liquid Glass backdrop blur without
  /// an outer `OpacityLayer` that would cut off screen backdrop sampling.
  Widget _glassCapsule({
    required BorderRadius borderRadius,
    required double radiusScalar,
    required Color fill,
    required Color sheen,
    required Color edge,
    required double opacity,
    required Widget child,
  }) {
    final alpha = opacity.clamp(0.0, 1.0).toDouble();
    if (alpha <= 0.005) return const SizedBox.shrink();
    final blurEnabled =
        theme.backdropBlurEnabled &&
        theme.transparencyMode != ShellTransparencyMode.off;
    final scaledFill = fill.withValues(alpha: fill.a * alpha);
    final scaledSheen = sheen.withValues(alpha: sheen.a * alpha);
    final scaledEdge = edge.withValues(alpha: edge.a * alpha);
    Widget foreground = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            Color.alphaBlend(scaledSheen, scaledFill),
            scaledFill,
          ],
        ),
        borderRadius: borderRadius,
        border: Border.all(color: scaledEdge, width: 1.0),
      ),
      child: child,
    );
    if (alpha < 0.999) {
      foreground = Opacity(opacity: alpha, child: foreground);
    }
    final Widget surface;
    if (blurEnabled && alpha > 0.02) {
      final filter = KitGlass.filterFor(
        theme,
        sigma: 13 * alpha,
        saturation: 1.0 + 0.25 * alpha,
        cornerRadius: radiusScalar,
      );
      final Widget backdrop = BackdropFilter(
        filterConfig: filter,
        blendMode: ui.BlendMode.srcOver,
        child: const SizedBox.expand(),
      );
      surface = ClipRRect(
        borderRadius: borderRadius,
        child: Stack(
          fit: StackFit.passthrough,
          children: <Widget>[
            Positioned.fill(child: backdrop),
            foreground,
          ],
        ),
      );
    } else {
      surface = foreground;
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: dockStackPlateShadow(theme, opacity: alpha),
      ),
      child: surface,
    );
  }

  /// The name on its own pre-measured Liquid Glass capsule beside the card.
  Widget _labelPill(({Color fill, Color ink, Color edge, Color sheen}) colours) {
    final pillW =
        row.pillWidth ?? DockStackFan.pillWidth(DockStackFan.labelMaxWidth);
    if (labelOpacity <= 0.005) {
      return SizedBox(width: pillW, height: DockStackFan.pillHeight);
    }
    final fill = dropTarget
        ? Color.alphaBlend(
            theme.kitAccent.withValues(alpha: 0.45),
            dockStackPlateFill,
          )
        : colours.fill;
    final r = DockStackFan.pillHeight / 2;
    return Transform.scale(
      scale: 0.36 + 0.64 * label,
      alignment: iconLeading ? Alignment.centerLeft : Alignment.centerRight,
      child: SizedBox(
        width: pillW,
        height: DockStackFan.pillHeight,
        child: _glassCapsule(
          borderRadius: BorderRadius.circular(r),
          radiusScalar: r,
          fill: fill,
          sheen: colours.sheen,
          edge: dropTarget ? theme.kitAccent : colours.edge,
          opacity: labelOpacity,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: DockStackFan.padX),
            child: Align(
              alignment: iconLeading
                  ? Alignment.centerRight
                  : Alignment.centerLeft,
              child: Text(
                row.fittedLabel,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.clip,
                style: dockStackPlateStyle(theme).copyWith(color: colours.ink),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The round Liquid Glass Open-in-Files button on the fan's top row.
  Widget _openMark(({Color fill, Color ink, Color edge, Color sheen}) colours) {
    final discRadius = kitStyle.value.disc(DockStackFan.openSize);
    return SizedBox.square(
      dimension: DockStackFan.thumbSize,
      child: Center(
        child: SizedBox.square(
          dimension: DockStackFan.openSize,
          child: _glassCapsule(
            borderRadius: discRadius,
            radiusScalar: DockStackFan.openSize / 2,
            fill: colours.fill,
            sheen: colours.sheen,
            edge: colours.edge,
            opacity: cardOpacity,
            child: Transform.rotate(
              angle: -tilt,
              child: Transform.flip(
                flipX: iconLeading,
                child: Padding(
                  padding: const EdgeInsets.all(12.5),
                  child: CustomPaint(
                    painter: DockCurvedOpenArrowPainter(colours.ink),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The preview card: natural-aspect thumbnail directly without a heavy box
  /// when an image/video/PDF preview exists, else a clean type icon card.
  Widget _previewCard() {
    final thumbPath = row.thumbnail;
    if (thumbPath != null && !(row.entry?.isDirectory ?? false)) {
      final ratio = (DockStackThumbs.aspectRatioCached(thumbPath) ?? 1.0)
          .clamp(0.42, 3.0);
      final w = ratio >= 1.0
          ? DockStackFan.thumbSize
          : math.max(22.0, DockStackFan.thumbSize * ratio);
      final h = ratio >= 1.0
          ? math.max(20.0, DockStackFan.thumbSize / ratio)
          : DockStackFan.thumbSize;
      final radius = BorderRadius.circular(kitStyle.value.radius(theme, 6));
      final subtleRim = theme.brightness == Brightness.dark
          ? Colors.white.withValues(alpha: 0.22)
          : Colors.black.withValues(alpha: 0.10);
      return SizedBox(
        width: DockStackFan.thumbSize,
        height: DockStackFan.thumbSize,
        child: Center(
          child: Container(
            width: w,
            height: h,
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(
                color: subtleRim,
                width: 0.65,
              ),
              boxShadow: dockStackPlateShadow(theme),
            ),
            child: ClipRRect(
              borderRadius: radius,
              child: Image.file(
                File(thumbPath),
                key: ValueKey<String>(
                  '$thumbPath:${DockStackThumbs.revisionFor(thumbPath)}',
                ),
                width: w,
                height: h,
                fit: BoxFit.cover,
                cacheWidth: (DockStackFan.thumbSize * 3).round(),
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => _fallbackCard(),
              ),
            ),
          ),
        ),
      );
    }
    final entry = row.entry;
    final textSnippet = entry != null && !entry.isDirectory
        ? DockTextThumb.snippet(entry.path)
        : null;
    if (textSnippet != null && entry != null) {
      final radius = BorderRadius.circular(kitStyle.value.radius(theme, 6));
      return SizedBox(
        width: DockStackFan.thumbSize,
        height: DockStackFan.thumbSize,
        child: Center(
          child: Container(
            width: DockStackFan.thumbSize * 0.82,
            height: DockStackFan.thumbSize,
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(
                color: Colors.black.withValues(alpha: 0.12),
                width: 0.75,
              ),
              boxShadow: dockStackPlateShadow(theme),
            ),
            child: ClipRRect(
              borderRadius: radius,
              child: DockTextPreviewCard(
                snippet: textSnippet,
                extension: entry.extension,
                size: DockStackFan.thumbSize,
              ),
            ),
          ),
        ),
      );
    }
    return _fallbackCard();
  }

  Widget _fallbackCard() {
    final entry = row.entry;
    if (entry != null && entry.isDirectory) {
      return SizedBox(
        width: DockStackFan.thumbSize,
        height: DockStackFan.thumbSize,
        child: Center(child: DockFolderIcon(size: DockStackFan.thumbSize)),
      );
    }
    if (entry != null && DockMimeIcons.iconPathCached(entry.path) != null) {
      return SizedBox(
        width: DockStackFan.thumbSize,
        height: DockStackFan.thumbSize,
        child: Center(
          child: DockStackItemIcon(
            entry: entry,
            thumbnail: null,
            size: DockStackFan.thumbSize,
          ),
        ),
      );
    }
    final docW = DockStackFan.thumbSize * DockDocumentCard.aspectRatio;
    return SizedBox(
      width: DockStackFan.thumbSize,
      height: DockStackFan.thumbSize,
      child: Center(
        child: Container(
          width: docW,
          height: DockStackFan.thumbSize,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            boxShadow: dockStackPlateShadow(theme),
          ),
          child: DockDocumentCard(
            icon: stackFileIcon(entry?.extension ?? ''),
            accent: stackFileColor(entry?.extension ?? ''),
            extension: entry?.extension ?? '',
            size: docW,
          ),
        ),
      ),
    );
  }
}

/// One grid cell: large natural-aspect preview (`56pt`) over a 1-line
/// middle-ellipsized caption.
class DockStackGridCellTile extends StatelessWidget {
  const DockStackGridCellTile({
    required this.row,
    required this.theme,
    required this.lit,
    this.lifting = false,
    this.dropTarget = false,
    super.key,
  });

  final DockStackRow row;
  final ShellThemeData theme;
  final bool lit;
  final bool lifting;
  final bool dropTarget;

  @override
  Widget build(BuildContext context) {
    final dark = theme.brightness == Brightness.dark;
    final palette = DockStackPalette.of(dark: dark);
    final highlight = dark
        ? Colors.white.withValues(alpha: 0.14)
        : Colors.black.withValues(alpha: 0.08);
    final isOpen = row.entry == null;
    final captionStyle = dockStackGridCaptionStyle(theme);
    return Opacity(
      opacity: lifting ? 0.35 : 1,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: dropTarget
              ? theme.kitAccent.withValues(alpha: 0.28)
              : lit
              ? highlight
              : null,
          borderRadius: BorderRadius.circular(kitStyle.value.radius(theme, 12)),
          border: dropTarget ? Border.all(color: theme.kitAccent) : null,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              SizedBox(
                width: 58,
                height: 58,
                child: Center(
                  child: isOpen
                      ? Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: palette.openFill,
                            border: Border.all(color: palette.openEdge),
                          ),
                          padding: const EdgeInsets.all(11.5),
                          child: CustomPaint(
                            painter: DockCurvedOpenArrowPainter(
                              palette.openInk,
                            ),
                          ),
                        )
                      : DockStackItemIcon(
                          entry: row.entry,
                          thumbnail: row.thumbnail,
                          size: 56,
                          preserveAspect: true,
                        ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                row.fittedLabel,
                maxLines: 1,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: captionStyle,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A file's preview: a thumbnail, the image itself, or a document/type icon.
class DockStackItemIcon extends StatelessWidget {
  const DockStackItemIcon({
    required this.entry,
    required this.thumbnail,
    required this.size,
    this.preserveAspect = false,
    super.key,
  });

  final DockStackEntry? entry;
  final String? thumbnail;
  final double size;
  final bool preserveAspect;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final current = entry;
    if (current == null) {
      return Icon(
        Icons.folder_rounded,
        size: size * 0.8,
        color: theme.kitAccent,
      );
    }
    if (current.isDirectory) return DockFolderIcon(size: size);
    final path = thumbnail;
    if (path == null) {
      final snippet = DockTextThumb.snippet(current.path);
      if (snippet != null) {
        final w = preserveAspect ? size * 0.78 : size;
        return ClipRRect(
          borderRadius: BorderRadius.circular(size * 0.14),
          child: SizedBox(
            width: w,
            height: size,
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(
                  color: Colors.black.withValues(alpha: 0.12),
                  width: 0.75,
                ),
              ),
              child: DockTextPreviewCard(
                snippet: snippet,
                extension: current.extension,
                size: w,
              ),
            ),
          ),
        );
      }
      return _glyph(current);
    }
    if (preserveAspect) {
      final ratio = (DockStackThumbs.aspectRatioCached(path) ?? 1.0).clamp(
        0.42,
        3.0,
      );
      final w = ratio >= 1.0 ? size : math.max(18.0, size * ratio);
      final h = ratio >= 1.0 ? math.max(16.0, size / ratio) : size;
      return _thumbImage(
        path,
        width: w,
        height: h,
        radius: math.max(4.0, math.min(w, h) * 0.14),
        entry: current,
      );
    }
    return _thumbImage(
      path,
      width: size,
      height: size,
      radius: size * 0.18,
      entry: current,
    );
  }

  Widget _thumbImage(
    String path, {
    required double width,
    required double height,
    required double radius,
    required DockStackEntry entry,
  }) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Image.file(
        File(path),
        key: ValueKey<String>('$path:${DockStackThumbs.revisionFor(path)}'),
        width: width,
        height: height,
        fit: BoxFit.cover,
        cacheWidth: (size * 3).round(),
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => _glyph(entry),
      ),
    );
  }

  Widget _glyph(DockStackEntry entry) {
    if (entry.isDirectory) return DockFolderIcon(size: size);
    final mimeIcon = DockMimeIcons.iconPathCached(entry.path);
    if (mimeIcon != null) {
      return Image.file(
        File(mimeIcon),
        key: ValueKey<String>(mimeIcon),
        width: size * 0.88,
        height: size * 0.88,
        fit: BoxFit.contain,
        cacheWidth: (size * 2).round(),
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => DockDocumentCard(
          icon: stackFileIcon(entry.extension),
          accent: stackFileColor(entry.extension),
          extension: entry.extension,
          size: size * DockDocumentCard.aspectRatio,
        ),
      );
    }
    return SizedBox(
      width: size * DockDocumentCard.aspectRatio,
      height: size,
      child: DockDocumentCard(
        icon: stackFileIcon(entry.extension),
        accent: stackFileColor(entry.extension),
        extension: entry.extension,
        size: size * DockDocumentCard.aspectRatio,
      ),
    );
  }
}

class DockStackAsyncDirectoryMenu extends StatefulWidget {
  const DockStackAsyncDirectoryMenu({
    required this.path,
    required this.depth,
    required this.showHiddenFiles,
    required this.zh,
    required this.onOpenEntry,
    this.onOpenFolder,
    super.key,
  });

  final String path;
  final int depth;
  final bool showHiddenFiles;
  final bool zh;
  final ValueChanged<DockStackEntry> onOpenEntry;
  final ValueChanged<String>? onOpenFolder;

  @override
  State<DockStackAsyncDirectoryMenu> createState() =>
      _DockStackAsyncDirectoryMenuState();
}

class _DockStackAsyncDirectoryMenuState
    extends State<DockStackAsyncDirectoryMenu> {
  static final Map<String, List<DockStackEntry>> _cache =
      <String, List<DockStackEntry>>{};

  List<DockStackEntry>? _entries;
  int _rev = 0;

  @override
  void initState() {
    super.initState();
    _entries = _cache[_cacheKey];
    dockThumbsRevision.addListener(_onThumbs);
    _load();
  }

  @override
  void didUpdateWidget(covariant DockStackAsyncDirectoryMenu oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path ||
        oldWidget.showHiddenFiles != widget.showHiddenFiles) {
      _entries = _cache[_cacheKey];
      _load();
    }
  }

  @override
  void dispose() {
    dockThumbsRevision.removeListener(_onThumbs);
    super.dispose();
  }

  String get _cacheKey => '${widget.path}|${widget.showHiddenFiles}';

  void _onThumbs() {
    if (mounted) setState(() {});
  }

  void _load() {
    final rev = ++_rev;
    unawaited(
      DockStackFiles.listAsync(
        widget.path,
        sort: DockStackSortMode.name,
        includeHidden: widget.showHiddenFiles,
      ).then((entries) {
        if (!mounted || rev != _rev) return;
        if (_cache.length >= 24) {
          _cache.remove(_cache.keys.first);
        }
        _cache[_cacheKey] = entries;
        final files = <String>[
          for (final entry in entries.take(40))
            if (!entry.isDirectory) entry.path,
        ];
        if (files.isNotEmpty) {
          unawaited(DockStackThumbs.request(files));
          unawaited(DockMimeIcons.request(files));
        }
        setState(() => _entries = entries);
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final entries = _entries;
    if (entries == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Text(
          widget.zh ? '正在加载…' : 'Loading…',
          style: context.shellTheme.text.systemBarCaption.inLook.copyWith(
            color: context.shellTheme.colors.textTertiary,
          ),
        ),
      );
    }
    final shown = entries.take(40);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (entries.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Text(
              widget.zh ? '文件夹是空的' : 'Empty folder',
              style: context.shellTheme.text.systemBarCaption.inLook.copyWith(
                color: context.shellTheme.colors.textTertiary,
              ),
            ),
          )
        else
          for (final entry in shown)
            if (entry.isDirectory && widget.depth < 2)
              DockMenuSubmenuRow(
                icon: Icons.folder_rounded,
                label: entry.name,
                onTap: widget.onOpenFolder == null
                    ? null
                    : () => widget.onOpenFolder!(entry.path),
                submenu: (_) => DockStackAsyncDirectoryMenu(
                  path: entry.path,
                  depth: widget.depth + 1,
                  showHiddenFiles: widget.showHiddenFiles,
                  zh: widget.zh,
                  onOpenEntry: widget.onOpenEntry,
                  onOpenFolder: widget.onOpenFolder,
                ),
              )
            else
              DockMenuRow(
                leading: SizedBox.square(
                  dimension: 20,
                  child: Center(
                    child: DockStackItemIcon(
                      entry: entry,
                      thumbnail: DockStackThumbs.preview(entry.path),
                      size: 19,
                      preserveAspect: true,
                    ),
                  ),
                ),
                label: entry.name,
                onTap: () => widget.onOpenEntry(entry),
              ),
        if (widget.onOpenFolder != null) ...<Widget>[
          const DockMenuSeparator(),
          DockMenuRow(
            icon: Icons.open_in_new_rounded,
            label: DockStackLayoutSolver.openLabel(widget.zh),
            onTap: () => widget.onOpenFolder!(widget.path),
          ),
        ],
      ],
    );
  }
}
