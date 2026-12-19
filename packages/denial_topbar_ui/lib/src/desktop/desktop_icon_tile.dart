/// Preset-authentic Desktop Icon Tile & macOS Stack Card widgets.
///
/// Visual design directly aligned with open-source desktop icon references:
/// - **Alpha-silhouette icon drop shadow** (KDE Plasma 6 `FolderItemDelegate.qml`
///   & macOS Finder): transparent PNG/SVG icons cast a soft contour-following
///   drop shadow via `ColorFiltered(BlendMode.srcIn)` + `ImageFiltered.blur`
///   instead of rectangular `BoxDecoration.boxShadow` boxes.
/// - **3-layer tight text halo** (KDE `libplasma` `ShadowedLabel.qml` &
///   `gtk4-ding`): keeps white desktop labels crisp on both bright snow and
///   dark wallpapers without muddy smudges.
/// - **Authentic 5-preset skins**:
///   - `mac` (`macSplit`): zero hover chrome on idle icons, translucent dark
///     plate behind selected icon + accent pill (or unfocused gray pill) on label.
///   - `taskbar` (`fluentBox`): Windows 11 Explorer unified Fluent rounded box.
///   - `material` (`materialTonal`): Material 3 `ShellAccentPalette` tonal card.
///   - `capsule` (`capsulePill`): theme-adaptive frosted floating pill.
///   - `omarchy` (`omarchyMono`): `0px` sharp monochrome wireframe + monospace.
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:denial_design/kit_l10n.dart' show kitIsChinese;
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/rendering.dart' show AppIconImage;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/desktop_icons_spec.dart';
import 'package:denial_services/desktop_file_actions.dart'
    show desktopTagById;
import 'package:denial_services/desktop_files_service.dart';
import 'package:denial_services/mime_icon_resolver.dart';
import 'package:flutter/material.dart'
    show
        Colors,
        Icons,
        InputBorder,
        InputDecoration,
        Material,
        MaterialType,
        TextField,
        TextSelectionTheme,
        TextSelectionThemeData;
import 'package:flutter/services.dart'
    show
        FilteringTextInputFormatter,
        KeyDownEvent,
        LogicalKeyboardKey,
        TextInputAction,
        TextInputFormatter,
        TextInputType;
import 'package:flutter/widgets.dart';

import '../surface/desktop_visibility_gate.dart' show DesktopVisibilityScope;

/// Immutable visual payload carried by `ShellDragPayload.extra['desktopVisual']`
/// so the top-layer drag ghost renders the exact desktop icon(s) at 120fps
/// without rebuilding or clipping behind windows, Dock, or Menu Bar.
class DesktopDragGhostVisual {
  const DesktopDragGhostVisual({
    required this.pile,
    required this.formation,
    required this.style,
    required this.sizePreset,
    required this.dimensions,
    required this.grabOffset,
    required this.collapsed,
    required this.copyMode,
  });

  final List<DesktopFileItem> pile;
  final List<({DesktopFileItem item, Offset relativeOffset})> formation;
  final DesktopIconsVisualStyle style;
  final DesktopIconsSizePreset sizePreset;
  final DesktopIconDimensions dimensions;
  final Offset grabOffset;
  final ValueNotifier<bool> collapsed;
  final ValueNotifier<bool> copyMode;
}

/// 3-layer tight halo inspired by KDE `ShadowedLabel.qml` (`spread: 0.35`,
/// `radius: 4.0`, `offset: (1, 1)`) and macOS Finder desktop labels.
const List<Shadow> kDesktopIconLabelShadows = <Shadow>[
  Shadow(color: Color(0xD8000000), offset: Offset(0, 0.8), blurRadius: 1.6),
  Shadow(color: Color(0x99000000), offset: Offset(0, 1.6), blurRadius: 4.2),
  Shadow(color: Color(0x7A000000), offset: Offset(0, 0), blurRadius: 1.0),
];

/// Renders one desktop file, folder, `.desktop` shortcut, or virtual item.
class DesktopIconTile extends StatefulWidget {
  const DesktopIconTile({
    required this.item,
    required this.style,
    required this.sizePreset,
    this.dimensions,
    required this.selected,
    required this.hasDesktopFocus,
    required this.isDropTarget,
    required this.isRenaming,
    this.isTrashDropTarget = false,
    this.isLaunching = false,
    this.renameController,
    this.renameFocusNode,
    this.onRenameSubmitted,
    this.onRenameCancelled,
    this.isGhost = false,
    super.key,
  });

  final DesktopFileItem item;
  final DesktopIconsVisualStyle style;
  final DesktopIconsSizePreset sizePreset;
  final DesktopIconDimensions? dimensions;
  final bool selected;
  final bool hasDesktopFocus;
  final bool isDropTarget;
  final bool isTrashDropTarget;
  final bool isLaunching;
  final bool isRenaming;
  final TextEditingController? renameController;
  final FocusNode? renameFocusNode;
  final ValueChanged<String>? onRenameSubmitted;
  final VoidCallback? onRenameCancelled;
  final bool isGhost;

  @override
  State<DesktopIconTile> createState() => _DesktopIconTileState();
}

class _DesktopIconTileState extends State<DesktopIconTile> {
  bool _hovered = false;

  @override
  void didUpdateWidget(covariant DesktopIconTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Bust Flutter's FileImage cache whenever an image file is modified in place.
    final prevThumb = oldWidget.item.thumbnailPath;
    final nextThumb = widget.item.thumbnailPath;
    if (nextThumb != null &&
        nextThumb == prevThumb &&
        widget.item.modifiedMs != oldWidget.item.modifiedMs) {
      FileImage(File(nextThumb)).evict();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShellTheme.of(context);
    final accent = KitStyle.of(context).accent(theme);
    final palette = theme.accentPalette;
    final isDark = theme.brightness == Brightness.dark;
    final lowPower = DesktopVisibilityScope.of(context).lowBatteryDowngrade;
    final size =
        widget.dimensions ?? DesktopIconDimensions.fromPreset(widget.sizePreset);
    final style = widget.style;
    final selected = widget.selected;
    final dropTarget = widget.isDropTarget;
    final hovered = _hovered && !widget.isGhost;

    final iconWidget = RepaintBoundary(
      child: _DesktopGlyph(
        item: widget.item,
        iconSize: size.iconSize,
        style: style,
        accent: accent,
        enableSilhouetteShadow: !lowPower && !widget.isGhost,
      ),
    );

    final isRightLabel = size.labelPosition == DesktopLabelPosition.right;
    final zh = kitIsChinese(context);
    final infoText = (!widget.isGhost && !widget.isRenaming && size.showItemInfo)
        ? _desktopItemInfoSubtitle(widget.item, zh: zh)
        : null;

    final labelWidget = widget.isRenaming && widget.renameController != null
        ? _InlineRenameBox(
            controller: widget.renameController!,
            focusNode: widget.renameFocusNode,
            fontSize: size.fontSize,
            maxWidth: isRightLabel ? 148 : size.cellWidth + 44,
            accent: accent,
            style: style,
            isDark: isDark,
            onSubmitted: widget.onRenameSubmitted,
            onCancelled: widget.onRenameCancelled,
          )
        : _DesktopLabel(
            text: widget.item.displayName,
            infoSubtitle: infoText,
            tags: widget.isGhost ? const <String>[] : widget.item.tags,
            style: style,
            fontSize: size.fontSize,
            selected: selected,
            hasDesktopFocus: widget.hasDesktopFocus,
            accent: accent,
            onContainer: palette.onContainer,
            alignStart: isRightLabel,
          );

    Widget buildBody(Widget glyph, Widget text, {double gap = 4}) {
      if (isRightLabel) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            glyph,
            SizedBox(width: gap + 3),
            Flexible(child: text),
          ],
        );
      }
      return Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.start,
        children: <Widget>[
          glyph,
          SizedBox(height: gap),
          Flexible(child: text),
        ],
      );
    }

    Widget content;
    switch (style) {
      case DesktopIconsVisualStyle.macSplit:
        // Authentic macOS Finder Desktop: ZERO hover chrome on idle icons;
        // selection shows a dark translucent rounded plate behind the icon and
        // a solid accent (or unfocused gray) capsule behind the label.
        final showPlate = selected || dropTarget;
        final platedIcon = Container(
          padding: const EdgeInsets.all(4.5),
          decoration: showPlate
              ? BoxDecoration(
                  color: dropTarget
                      ? accent.withValues(alpha: 0.34)
                      : const Color(0x4A000000),
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(
                    color: dropTarget
                        ? accent.withValues(alpha: 0.92)
                        : const Color(0x52FFFFFF),
                    width: dropTarget ? 1.5 : 1.0,
                  ),
                )
              : null,
          child: iconWidget,
        );
        content = buildBody(platedIcon, labelWidget, gap: 3);

      case DesktopIconsVisualStyle.fluentBox:
        // Authentic Windows 11 Explorer Fluent selection & hover box.
        final showBox = selected || dropTarget || hovered;
        content = Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 5),
          decoration: showBox
              ? BoxDecoration(
                  color: dropTarget
                      ? accent.withValues(alpha: 0.36)
                      : selected
                      ? accent.withValues(
                          alpha: widget.hasDesktopFocus ? 0.28 : 0.18,
                        )
                      : const Color(0x1EFFFFFF),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: dropTarget
                        ? accent.withValues(alpha: 0.95)
                        : selected
                        ? accent.withValues(
                            alpha: widget.hasDesktopFocus ? 0.85 : 0.55,
                          )
                        : const Color(0x36FFFFFF),
                    width: 1.0,
                  ),
                )
              : null,
          child: buildBody(iconWidget, labelWidget, gap: 5),
        );

      case DesktopIconsVisualStyle.materialTonal:
        // Authentic Material 3 dynamic HCT container card.
        final showCard = selected || dropTarget || hovered;
        content = Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          decoration: showCard
              ? BoxDecoration(
                  color: dropTarget
                      ? palette.container.withValues(alpha: 0.92)
                      : selected
                      ? palette.container.withValues(alpha: 0.88)
                      : theme.colors.surfaceContainer.withValues(alpha: 0.36),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: dropTarget
                        ? palette.primary
                        : selected
                        ? palette.outline.withValues(alpha: 0.82)
                        : const Color(0x2EFFFFFF),
                    width: selected || dropTarget ? 1.4 : 1.0,
                  ),
                )
              : null,
          child: buildBody(iconWidget, labelWidget, gap: 4),
        );

      case DesktopIconsVisualStyle.capsulePill:
        final showPill = selected || dropTarget || hovered;
        final pillFill = isDark
            ? theme.colors.surfaceContainerHigh.withValues(alpha: 0.62)
            : theme.colors.surfaceContainerHigh.withValues(alpha: 0.52);
        content = Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          decoration: showPill
              ? BoxDecoration(
                  color: dropTarget
                      ? accent.withValues(alpha: 0.32)
                      : selected
                      ? pillFill
                      : const Color(0x22FFFFFF),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: dropTarget
                        ? accent.withValues(alpha: 0.90)
                        : selected
                        ? accent.withValues(alpha: 0.72)
                        : const Color(0x30FFFFFF),
                    width: 1.0,
                  ),
                )
              : null,
          child: buildBody(iconWidget, labelWidget, gap: 4),
        );

      case DesktopIconsVisualStyle.omarchyMono:
        final showFrame = selected || dropTarget || hovered;
        content = Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          decoration: showFrame
              ? BoxDecoration(
                  color: dropTarget
                      ? const Color(0x44FFFFFF)
                      : selected
                      ? const Color(0x38000000)
                      : const Color(0x18FFFFFF),
                  borderRadius: BorderRadius.zero,
                  border: Border.all(
                    color: dropTarget || selected
                        ? Colors.white
                        : const Color(0x80FFFFFF),
                    width: 1.0,
                  ),
                )
              : null,
          child: buildBody(iconWidget, labelWidget, gap: 4),
        );
    }

    final dropColor = widget.isTrashDropTarget
        ? const Color(0xFFFF453A)
        : accent;
    if (widget.isTrashDropTarget && dropTarget) {
      content = DecoratedBox(
        decoration: BoxDecoration(
          color: dropColor.withValues(alpha: 0.20),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: dropColor.withValues(alpha: 0.85),
            width: 1.4,
          ),
        ),
        child: content,
      );
    }
    if (widget.isLaunching) {
      content = AnimatedScale(
        scale: 1.07,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOutBack,
        child: content,
      );
    }

    return MouseRegion(
      cursor: MouseCursor.defer,
      onEnter: style == DesktopIconsVisualStyle.macSplit
          ? null
          : (_) {
              if (!_hovered && mounted) setState(() => _hovered = true);
            },
      onExit: style == DesktopIconsVisualStyle.macSplit
          ? null
          : (_) {
              if (_hovered && mounted) setState(() => _hovered = false);
            },
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: size.cellWidth,
          maxWidth: size.cellWidth,
          minHeight: size.cellHeight,
          maxHeight: (selected &&
                  style == DesktopIconsVisualStyle.macSplit &&
                  !widget.isRenaming &&
                  !widget.isGhost)
              ? size.cellHeight + 34
              : size.cellHeight,
        ),
        child: Align(
          alignment: Alignment.topCenter,
          heightFactor: 1.0,
          child: content,
        ),
      ),
    );
  }
}

/// Renders an authentic macOS-style fanned Desktop Stack card showing the real
/// top 3 items in the stack angled cleanly behind one another.
class DesktopStackTile extends StatelessWidget {
  const DesktopStackTile({
    required this.title,
    required this.items,
    required this.expanded,
    required this.style,
    required this.sizePreset,
    this.dimensions,
    required this.zh,
    super.key,
  });

  final String title;
  final List<DesktopFileItem> items;
  final bool expanded;
  final DesktopIconsVisualStyle style;
  final DesktopIconsSizePreset sizePreset;
  final DesktopIconDimensions? dimensions;
  final bool zh;

  @override
  Widget build(BuildContext context) {
    final theme = ShellTheme.of(context);
    final accent = KitStyle.of(context).accent(theme);
    final lowPower = DesktopVisibilityScope.of(context).lowBatteryDowngrade;
    final size = dimensions ?? DesktopIconDimensions.fromPreset(sizePreset);
    final iconSz = size.iconSize;
    final cardSz = iconSz * 0.88;

    return MouseRegion(
      cursor: MouseCursor.defer,
      child: SizedBox(
        width: size.cellWidth,
        height: size.cellHeight,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              padding: const EdgeInsets.all(4.5),
              decoration: expanded
                  ? BoxDecoration(
                      color: const Color(0x4A000000),
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(
                        color: accent.withValues(alpha: 0.80),
                        width: 1.0,
                      ),
                    )
                  : null,
              child: RepaintBoundary(
                child: SizedBox(
                  width: iconSz,
                  height: iconSz,
                  child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.center,
                  children: <Widget>[
                    // 3rd real item fanned back-left (-7.5 deg)
                    if (items.length >= 3)
                      Transform.translate(
                        offset: const Offset(-3.0, -1.0),
                        child: Transform.rotate(
                          angle: -0.13,
                          child: _DesktopGlyph(
                            item: items[2],
                            iconSize: cardSz * 0.92,
                            style: style,
                            accent: accent,
                            enableSilhouetteShadow: false,
                          ),
                        ),
                      ),
                    // 2nd real item fanned back-right (+5.5 deg)
                    if (items.length >= 2)
                      Transform.translate(
                        offset: const Offset(3.0, -0.5),
                        child: Transform.rotate(
                          angle: 0.095,
                          child: _DesktopGlyph(
                            item: items[1],
                            iconSize: cardSz * 0.96,
                            style: style,
                            accent: accent,
                            enableSilhouetteShadow: false,
                          ),
                        ),
                      ),
                    // Top real item with silhouette drop shadow
                    _DesktopGlyph(
                      item: items.first,
                      iconSize: cardSz,
                      style: style,
                      accent: accent,
                      enableSilhouetteShadow: !lowPower,
                    ),
                    // Compact macOS stack count badge
                    Positioned(
                      right: -4,
                      top: -4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: expanded ? accent : const Color(0xD41C2029),
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(
                            color: const Color(0x5AFFFFFF),
                            width: 0.8,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            if (expanded) ...<Widget>[
                              const Icon(
                                Icons.keyboard_arrow_up_rounded,
                                size: 11,
                                color: Colors.white,
                              ),
                              const SizedBox(width: 1),
                            ],
                            Text(
                              '${items.length}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                height: 1.1,
                                decoration: TextDecoration.none,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              ),
            ),
            const SizedBox(height: 3),
            _DesktopLabel(
              text: title,
              style: style,
              fontSize: size.fontSize,
              selected: expanded,
              hasDesktopFocus: true,
              accent: accent,
              onContainer: theme.accentPalette.onContainer,
            ),
          ],
        ),
      ),
    );
  }
}

/// Compact inline tag dots rendered directly before the filename label, matching
/// macOS Finder's desktop tag presentation (solid color circles for built-in
/// color tags, hollow translucent rings for custom text tags).
class _DesktopTagDots extends StatelessWidget {
  const _DesktopTagDots({required this.tags, required this.dotSize});

  final List<String> tags;
  final double dotSize;

  @override
  Widget build(BuildContext context) {
    final cleaned = <String>[
      for (final raw in tags)
        if (raw.trim().isNotEmpty) raw.trim(),
    ];
    if (cleaned.isEmpty) return const SizedBox.shrink();
    final shown = cleaned.take(3).toList(growable: false);
    final dot = dotSize.clamp(6.5, 9.5);
    final overlap = dot * 0.48;
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: SizedBox(
        width: dot + overlap * (shown.length - 1),
        height: dot,
        child: Stack(
          children: <Widget>[
            for (var i = 0; i < shown.length; i++)
              () {
                final builtin = desktopTagById(shown[i]);
                return Positioned(
                  left: overlap * i,
                  child: Container(
                    width: dot,
                    height: dot,
                    decoration: BoxDecoration(
                      color: builtin != null
                          ? Color(builtin.colorArgb)
                          : const Color(0x38000000),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: builtin != null
                            ? const Color(0xB8FFFFFF)
                            : const Color(0xD8FFFFFF),
                        width: builtin != null ? 0.75 : 1.15,
                      ),
                      boxShadow: const <BoxShadow>[
                        BoxShadow(
                          color: Color(0x40000000),
                          blurRadius: 1.8,
                          offset: Offset(0, 0.6),
                        ),
                      ],
                    ),
                  ),
                );
              }(),
          ],
        ),
      ),
    );
  }
}

String? _desktopItemInfoSubtitle(DesktopFileItem item, {required bool zh}) {
  if (item.kind == DesktopItemKind.virtualTrash) {
    return item.trashCount == 0
        ? (zh ? '空' : 'Empty')
        : (zh ? '${item.trashCount} 项' : '${item.trashCount} items');
  }
  if (item.kind == DesktopItemKind.virtualHome ||
      item.kind == DesktopItemKind.directory) {
    return zh ? '文件夹' : 'Folder';
  }
  if (item.kind == DesktopItemKind.virtualVolume) {
    return zh ? '外置卷' : 'Volume';
  }
  if (item.kind == DesktopItemKind.desktopEntry) {
    return zh ? '应用' : 'App';
  }
  final b = item.sizeBytes;
  if (b < 1024) return '$b B';
  if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(1)} KB';
  if (b < 1024 * 1024 * 1024) {
    return '${(b / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(b / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
}

final Map<String, String> _middleTruncateCache = <String, String>{};
const int _kMiddleTruncateCacheLimit = 256;

/// Truncates [text] in the middle with an ellipsis (`…`) when it exceeds
/// [maxLines] within [maxWidth], preserving the trailing file extension like
/// macOS Finder. Results are bounded-cached to avoid redundant `TextPainter`
/// layouts during selection/focus/drag rebuilds.
String _middleTruncateToFit({
  required String text,
  required TextStyle style,
  required double maxWidth,
  required int maxLines,
  double reservedLeadingWidth = 0,
}) {
  if (text.length <= 8 || maxWidth <= 24) return text;
  final available = (maxWidth - reservedLeadingWidth).clamp(24.0, maxWidth);
  final cacheKey =
      '$text|${style.fontSize?.toStringAsFixed(1)}|${style.fontWeight?.value}|${style.fontFamily ?? ''}|${available.round()}|$maxLines';
  final cached = _middleTruncateCache[cacheKey];
  if (cached != null) return cached;

  bool fits(String candidate) {
    final tp = TextPainter(
      text: TextSpan(text: candidate, style: style),
      textDirection: TextDirection.ltr,
      maxLines: maxLines,
    )..layout(maxWidth: available);
    final exceeded = tp.didExceedMaxLines;
    tp.dispose();
    return !exceeded;
  }

  String store(String value) {
    if (_middleTruncateCache.length >= _kMiddleTruncateCacheLimit) {
      _middleTruncateCache.remove(_middleTruncateCache.keys.first);
    }
    _middleTruncateCache[cacheKey] = value;
    return value;
  }

  if (fits(text)) return store(text);

  final runes = text.runes.toList(growable: false);
  if (runes.length <= 6) return store(text);
  final dot = text.lastIndexOf('.');
  final suffixLen = (dot > 0 && dot < text.length - 1 && text.length - dot <= 10)
      ? text.substring(dot).runes.length + 3
      : 6;
  final tailCount = suffixLen.clamp(4, runes.length ~/ 2);
  var lo = 1;
  var hi = runes.length - tailCount - 1;
  String best =
      '${String.fromCharCodes(runes.sublist(0, 1))}…${String.fromCharCodes(runes.sublist(runes.length - tailCount))}';
  while (lo <= hi) {
    final mid = (lo + hi) >> 1;
    final cand =
        '${String.fromCharCodes(runes.sublist(0, mid))}…${String.fromCharCodes(runes.sublist(runes.length - tailCount))}';
    if (fits(cand)) {
      best = cand;
      lo = mid + 1;
    } else {
      hi = mid - 1;
    }
  }
  return store(best);
}

class _DesktopLabel extends StatelessWidget {
  const _DesktopLabel({
    required this.text,
    required this.style,
    required this.fontSize,
    required this.selected,
    required this.hasDesktopFocus,
    required this.accent,
    required this.onContainer,
    this.tags = const <String>[],
    this.infoSubtitle,
    this.alignStart = false,
  });

  final String text;
  final List<String> tags;
  final String? infoSubtitle;
  final bool alignStart;
  final DesktopIconsVisualStyle style;
  final double fontSize;
  final bool selected;
  final bool hasDesktopFocus;
  final Color accent;
  final Color onContainer;

  @override
  Widget build(BuildContext context) {
    final isMacSelected =
        style == DesktopIconsVisualStyle.macSplit && selected;
    final isMaterialSelected =
        style == DesktopIconsVisualStyle.materialTonal && selected;
    final isOmarchy = style == DesktopIconsVisualStyle.omarchyMono;
    final isOmarchySelected = isOmarchy && selected;

    final Color textColor;
    if (isOmarchySelected) {
      textColor = Colors.black;
    } else if (isMaterialSelected) {
      textColor = onContainer;
    } else {
      textColor = Colors.white;
    }

    final noShadow = isMacSelected || isOmarchySelected || isMaterialSelected;
    final hasTags = tags.any((id) => id.trim().isNotEmpty);
    final labelStyle = TextStyle(
      color: textColor,
      fontSize: fontSize,
      fontWeight: (isMacSelected || isOmarchySelected || isMaterialSelected)
          ? FontWeight.w600
          : FontWeight.w500,
      fontFamily: isOmarchy ? 'monospace' : null,
      height: 1.18,
      decoration: TextDecoration.none,
      shadows: noShadow ? null : kDesktopIconLabelShadows,
    );
    final maxLines = isMacSelected ? 4 : 2;
    final align = alignStart ? TextAlign.left : TextAlign.center;

    Widget buildText(double maxWidth) {
      final dotReserve = hasTags ? (fontSize * 0.68 * 1.9 + 6) : 0.0;
      final display = (!selected && maxWidth.isFinite)
          ? _middleTruncateToFit(
              text: text,
              style: labelStyle,
              maxWidth: maxWidth,
              maxLines: maxLines,
              reservedLeadingWidth: dotReserve,
            )
          : text;
      return hasTags
          ? Text.rich(
              TextSpan(
                children: <InlineSpan>[
                  WidgetSpan(
                    alignment: PlaceholderAlignment.middle,
                    child: _DesktopTagDots(
                      tags: tags,
                      dotSize: fontSize * 0.68,
                    ),
                  ),
                  TextSpan(text: display),
                ],
              ),
              maxLines: maxLines,
              overflow: TextOverflow.ellipsis,
              textAlign: align,
              style: labelStyle,
            )
          : Text(
              display,
              maxLines: maxLines,
              overflow: TextOverflow.ellipsis,
              textAlign: align,
              style: labelStyle,
            );
    }

    final Widget label = LayoutBuilder(
      builder: (_, constraints) => buildText(constraints.maxWidth),
    );

    Widget primary;
    if (isMacSelected) {
      // Apple HIG: focused selection uses accent fill; unfocused uses muted gray.
      primary = Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
        decoration: BoxDecoration(
          color: hasDesktopFocus ? accent : const Color(0xA66E7685),
          borderRadius: BorderRadius.circular(4),
        ),
        child: label,
      );
    } else if (isOmarchySelected) {
      primary = Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
        color: Colors.white,
        child: label,
      );
    } else {
      primary = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: label,
      );
    }

    if (infoSubtitle == null || infoSubtitle!.isEmpty) return primary;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment:
          alignStart ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      children: <Widget>[
        primary,
        const SizedBox(height: 1),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: Text(
            infoSubtitle!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: align,
            style: TextStyle(
              color: isMaterialSelected
                  ? onContainer.withValues(alpha: 0.78)
                  : const Color(0xD6E4ECFA),
              fontSize: (fontSize - 2.0).clamp(9.0, 12.0),
              fontWeight: FontWeight.w500,
              fontFamily: isOmarchy ? 'monospace' : null,
              height: 1.15,
              decoration: TextDecoration.none,
              shadows: isMaterialSelected ? null : kDesktopIconLabelShadows,
            ),
          ),
        ),
      ],
    );
  }
}

class _InlineRenameBox extends StatelessWidget {
  const _InlineRenameBox({
    required this.controller,
    required this.fontSize,
    required this.maxWidth,
    required this.accent,
    required this.style,
    required this.isDark,
    this.focusNode,
    this.onSubmitted,
    this.onCancelled,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  final double fontSize;
  final double maxWidth;
  final Color accent;
  final DesktopIconsVisualStyle style;
  final bool isDark;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onCancelled;

  double _measureBoxWidth(String text, TextStyle textStyle) {
    final sample = text.isEmpty ? 'W' : text;
    final painter = TextPainter(
      text: TextSpan(text: sample, style: textStyle),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final measured = painter.width;
    painter.dispose();
    // Hug the text tightly like macOS Finder with comfortable cursor breathing
    // room, capping cleanly at [maxWidth] before wrapping onto line 2-3.
    return (measured + 20.0).clamp(56.0, maxWidth);
  }

  @override
  Widget build(BuildContext context) {
    final isMono = style == DesktopIconsVisualStyle.omarchyMono;
    final isFluent = style == DesktopIconsVisualStyle.fluentBox;
    final fill = isMono
        ? (isDark ? const Color(0xF50B0E14) : const Color(0xFAFFFFFF))
        : (isDark ? const Color(0xF220242E) : const Color(0xFAFFFFFF));
    final ink = isDark ? const Color(0xFFF5F7FA) : const Color(0xFF111827);
    final selectionBg = accent.withValues(alpha: isDark ? 0.48 : 0.28);
    final radius = isMono
        ? BorderRadius.zero
        : BorderRadius.circular(isFluent ? 4.0 : 4.5);
    final textStyle = TextStyle(
      color: ink,
      fontSize: fontSize,
      fontWeight: FontWeight.w500,
      fontFamily: isMono ? 'monospace' : null,
      height: 1.18,
    );

    final decoration = isFluent
        ? BoxDecoration(
            color: fill,
            borderRadius: radius,
            border: Border.all(
              color: isDark
                  ? const Color(0x38FFFFFF)
                  : const Color(0x28000000),
              width: 1,
            ),
            boxShadow: const <BoxShadow>[
              BoxShadow(
                color: Color(0x2E000000),
                blurRadius: 6,
                offset: Offset(0, 2),
              ),
            ],
          )
        : BoxDecoration(
            color: fill,
            borderRadius: radius,
            border: Border.all(
              color: isMono
                  ? ink
                  : accent.withValues(alpha: isDark ? 0.92 : 0.85),
              width: 1.0,
            ),
            boxShadow: isMono
                ? null
                : <BoxShadow>[
                    // Signature macOS Finder soft focus halo ring.
                    BoxShadow(
                      color: accent.withValues(alpha: isDark ? 0.38 : 0.32),
                      blurRadius: 1.5,
                      spreadRadius: 2.2,
                    ),
                    BoxShadow(
                      color: Color(isDark ? 0x52000000 : 0x24000000),
                      blurRadius: 6,
                      offset: const Offset(0, 1.5),
                    ),
                  ],
          );

    return OverflowBox(
      maxWidth: maxWidth,
      minWidth: 0,
      maxHeight: fontSize * 4.2 + 18,
      minHeight: 0,
      alignment: Alignment.topCenter,
      child: ValueListenableBuilder<TextEditingValue>(
        valueListenable: controller,
        builder: (context, value, _) {
          final width = _measureBoxWidth(value.text, textStyle);
          final editor = Padding(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
            child: Material(
              type: MaterialType.transparency,
              child: TextSelectionTheme(
                data: TextSelectionThemeData(
                  cursorColor: accent,
                  selectionColor: selectionBg,
                  selectionHandleColor: accent,
                ),
                child: Focus(
                  onKeyEvent: (_, ev) {
                    if (ev is KeyDownEvent) {
                      if (ev.logicalKey == LogicalKeyboardKey.escape) {
                        onCancelled?.call();
                        return KeyEventResult.handled;
                      }
                      if (ev.logicalKey == LogicalKeyboardKey.enter ||
                          ev.logicalKey == LogicalKeyboardKey.numpadEnter) {
                        onSubmitted?.call(controller.text);
                        return KeyEventResult.handled;
                      }
                    }
                    return KeyEventResult.ignored;
                  },
                  child: TextField(
                    controller: controller,
                    focusNode: focusNode,
                    autofocus: true,
                    keyboardType: TextInputType.text,
                    inputFormatters: <TextInputFormatter>[
                      FilteringTextInputFormatter.singleLineFormatter,
                    ],
                    minLines: 1,
                    maxLines: 3,
                    textInputAction: TextInputAction.done,
                    textAlign: TextAlign.center,
                    style: textStyle,
                    cursorColor: accent,
                    cursorWidth: 1.5,
                    cursorRadius: const Radius.circular(1),
                    decoration: const InputDecoration(
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(
                        vertical: 1.5,
                        horizontal: 1,
                      ),
                      border: InputBorder.none,
                    ),
                    onSubmitted: onSubmitted,
                    onTapOutside: (_) => onSubmitted?.call(controller.text),
                  ),
                ),
              ),
            ),
          );
          return Container(
            width: width,
            clipBehavior: isFluent ? Clip.antiAlias : Clip.none,
            decoration: decoration,
            child: isFluent
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      editor,
                      ColoredBox(
                        color: accent,
                        child: const SizedBox(height: 2),
                      ),
                    ],
                  )
                : editor,
          );
        },
      ),
    );
  }
}

/// True alpha-channel contour drop shadow for transparent PNG/SVG desktop icons,
/// matching KDE Plasma 6 `FolderItemDelegate.qml` (`verticalOffset: 1.5`,
/// `radius: ~4.5`, `opacity: ~0.45`) and macOS Finder `drop-shadow(...)`.
class _SilhouetteDropShadow extends StatelessWidget {
  const _SilhouetteDropShadow({
    required this.enabled,
    required this.dimmed,
    required this.child,
  });

  final bool enabled;
  final bool dimmed;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!enabled) return child;
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: <Widget>[
        IgnorePointer(
          child: Transform.translate(
            offset: const Offset(0, 1.8),
            child: ImageFiltered(
              imageFilter: ui.ImageFilter.blur(
                sigmaX: 2.4,
                sigmaY: 2.4,
                tileMode: ui.TileMode.decal,
              ),
              child: ColorFiltered(
                colorFilter: ColorFilter.mode(
                  dimmed ? const Color(0x3D000000) : const Color(0x70000000),
                  BlendMode.srcIn,
                ),
                child: child,
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

class _DesktopGlyph extends StatelessWidget {
  const _DesktopGlyph({
    required this.item,
    required this.iconSize,
    required this.style,
    required this.accent,
    required this.enableSilhouetteShadow,
  });

  final DesktopFileItem item;
  final double iconSize;
  final DesktopIconsVisualStyle style;
  final Color accent;
  final bool enableSilhouetteShadow;

  String? _resolveIconAssetPath() {
    if (item.thumbnailPath != null && item.thumbnailPath!.isNotEmpty) {
      return item.thumbnailPath;
    }
    if (item.kind == DesktopItemKind.virtualTrash) {
      final key = item.trashCount > 0 ? 'user-trash-full' : 'user-trash';
      return MimeIconResolver.iconAssetByNameCached(key);
    }
    if (item.kind == DesktopItemKind.virtualHome) {
      return MimeIconResolver.iconAssetByNameCached('user-home');
    }
    if (item.kind == DesktopItemKind.virtualVolume) {
      return MimeIconResolver.iconAssetByNameCached('drive-removable-media');
    }
    if (item.iconName.isNotEmpty) {
      final byName = MimeIconResolver.iconAssetByNameCached(item.iconName);
      if (byName != null) return byName;
    }
    if (item.kind == DesktopItemKind.directory) {
      return MimeIconResolver.iconAssetByNameCached('folder');
    }
    return MimeIconResolver.iconAssetPathCached(item.path);
  }

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context).clamp(1.0, 3.0);
    final decodePx = (iconSize * dpr).round().clamp(32, 256);
    final assetPath = _resolveIconAssetPath();
    final isSvg = assetPath != null && assetPath.toLowerCase().endsWith('.svg');
    final isThumb =
        item.thumbnailPath != null &&
        assetPath == item.thumbnailPath &&
        item.kind == DesktopItemKind.file;

    Widget core;
    if (assetPath != null && isSvg) {
      core = _SilhouetteDropShadow(
        enabled: enableSilhouetteShadow,
        dimmed: item.isHidden,
        child: SizedBox(
          width: iconSize,
          height: iconSize,
          child: AppIconImage(iconPath: assetPath),
        ),
      );
    } else if (assetPath != null) {
      if (isThumb) {
        // Real opaque photo/screenshot thumbnail: preserve original aspect
        // ratio inside a crisp macOS white photo frame + layered drop shadows
        // so landscape screenshots read as landscape cards, never cropped squares.
        final radius = style == DesktopIconsVisualStyle.omarchyMono ? 0.0 : 4.5;
        final borderW = style == DesktopIconsVisualStyle.macSplit ? 2.0 : 1.2;
        final innerMax = (iconSize - borderW * 2).clamp(16.0, 256.0);
        core = SizedBox(
          width: iconSize,
          height: iconSize,
          child: Center(
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(radius),
                border: Border.all(
                  color: style == DesktopIconsVisualStyle.macSplit
                      ? const Color(0xF0FFFFFF)
                      : const Color(0xB8FFFFFF),
                  width: borderW,
                ),
                boxShadow: const <BoxShadow>[
                  BoxShadow(
                    color: Color(0x46000000),
                    blurRadius: 8,
                    offset: Offset(0, 3),
                  ),
                  BoxShadow(
                    color: Color(0x28000000),
                    blurRadius: 2,
                    offset: Offset(0, 1),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(
                  radius > borderW ? radius - borderW * 0.6 : 0.0,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: innerMax,
                    maxHeight: innerMax,
                  ),
                  child: Image.file(
                    File(assetPath),
                    key: ValueKey<String>('$assetPath:${item.modifiedMs}'),
                    cacheWidth: decodePx,
                    fit: BoxFit.contain,
                    filterQuality: FilterQuality.medium,
                    gaplessPlayback: true,
                    errorBuilder: (_, _, _) => _VectorFallbackGlyph(
                      item: item,
                      iconSize: iconSize,
                      style: style,
                      accent: accent,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      } else {
        final img = Image.file(
          File(assetPath),
          key: ValueKey<String>('$assetPath:${item.modifiedMs}'),
          width: iconSize,
          height: iconSize,
          cacheWidth: decodePx,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => _VectorFallbackGlyph(
            item: item,
            iconSize: iconSize,
            style: style,
            accent: accent,
          ),
        );
        // Transparent PNG app/MIME icon: true silhouette drop shadow!
        core = _SilhouetteDropShadow(
          enabled: enableSilhouetteShadow,
          dimmed: item.isHidden,
          child: img,
        );
      }
    } else {
      core = _VectorFallbackGlyph(
        item: item,
        iconSize: iconSize,
        style: style,
        accent: accent,
      );
    }

    if (item.kind == DesktopItemKind.symlink || item.isBrokenLink) {
      return SizedBox(
        width: iconSize,
        height: iconSize,
        child: Stack(
          clipBehavior: Clip.none,
          children: <Widget>[
            Positioned.fill(child: core),
            Positioned(
              left: 0,
              bottom: 0,
              child: Container(
                width: iconSize * 0.30,
                height: iconSize * 0.30,
                decoration: BoxDecoration(
                  color: item.isBrokenLink
                      ? const Color(0xFFE53935)
                      : const Color(0xF2FFFFFF),
                  borderRadius: BorderRadius.circular(4),
                  boxShadow: const <BoxShadow>[
                    BoxShadow(color: Color(0x55000000), blurRadius: 3),
                  ],
                ),
                child: Icon(
                  item.isBrokenLink
                      ? Icons.link_off_rounded
                      : Icons.turn_right_rounded,
                  size: iconSize * 0.20,
                  color: item.isBrokenLink ? Colors.white : Colors.black87,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return SizedBox(width: iconSize, height: iconSize, child: core);
  }
}

class _VectorFallbackGlyph extends StatelessWidget {
  const _VectorFallbackGlyph({
    required this.item,
    required this.iconSize,
    required this.style,
    required this.accent,
  });

  final DesktopFileItem item;
  final double iconSize;
  final DesktopIconsVisualStyle style;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final radius = style == DesktopIconsVisualStyle.omarchyMono ? 0.0 : 10.0;
    const softShadow = <BoxShadow>[
      BoxShadow(color: Color(0x3D000000), blurRadius: 8, offset: Offset(0, 3)),
      BoxShadow(color: Color(0x26000000), blurRadius: 2, offset: Offset(0, 1)),
    ];

    if (item.kind == DesktopItemKind.directory ||
        item.kind == DesktopItemKind.virtualHome) {
      final isHome = item.kind == DesktopItemKind.virtualHome;
      final folderColor = style == DesktopIconsVisualStyle.macSplit
          ? const Color(0xFF4CA8FF)
          : style == DesktopIconsVisualStyle.fluentBox
          ? const Color(0xFFF6C244)
          : accent;
      return Container(
        width: iconSize,
        height: iconSize,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[
              Color.lerp(folderColor, Colors.white, 0.20)!,
              folderColor,
            ],
          ),
          borderRadius: BorderRadius.circular(radius),
          boxShadow: softShadow,
        ),
        child: Icon(
          isHome ? Icons.home_rounded : Icons.folder_rounded,
          size: iconSize * 0.58,
          color: Colors.white.withValues(alpha: 0.94),
        ),
      );
    }

    if (item.kind == DesktopItemKind.virtualTrash) {
      final full = item.trashCount > 0;
      return Container(
        width: iconSize,
        height: iconSize,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: full
                ? const <Color>[Color(0xFFD5DCE6), Color(0xFF8B95A5)]
                : const <Color>[Color(0xFFE5EAF2), Color(0xFFA7B0BE)],
          ),
          borderRadius: BorderRadius.circular(radius),
          boxShadow: softShadow,
        ),
        child: Icon(
          full ? Icons.delete_rounded : Icons.delete_outline_rounded,
          size: iconSize * 0.58,
          color: const Color(0xFF28303D),
        ),
      );
    }

    if (item.kind == DesktopItemKind.virtualVolume) {
      return Container(
        width: iconSize,
        height: iconSize,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[Color(0xFFE8ECF2), Color(0xFFA2ABB8)],
          ),
          borderRadius: BorderRadius.circular(radius),
          boxShadow: softShadow,
        ),
        child: Icon(
          Icons.usb_rounded,
          size: iconSize * 0.54,
          color: const Color(0xFF263040),
        ),
      );
    }

    if (item.kind == DesktopItemKind.desktopEntry) {
      return Container(
        width: iconSize,
        height: iconSize,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[
              accent,
              Color.lerp(accent, const Color(0xFF1A1E2A), 0.35)!,
            ],
          ),
          borderRadius: BorderRadius.circular(radius),
          boxShadow: softShadow,
        ),
        child: Icon(
          Icons.apps_rounded,
          size: iconSize * 0.54,
          color: Colors.white,
        ),
      );
    }

    return _FoldedDocumentGlyph(
      extension: item.extension,
      iconSize: iconSize,
      mono: style == DesktopIconsVisualStyle.omarchyMono,
      accent: accent,
    );
  }
}

/// Crisp dog-eared folded document fallback with color-coded extension capsule,
/// used when the active Linux icon theme lacks a MIME icon for a file type.
class _FoldedDocumentGlyph extends StatelessWidget {
  const _FoldedDocumentGlyph({
    required this.extension,
    required this.iconSize,
    required this.mono,
    required this.accent,
  });

  final String extension;
  final double iconSize;
  final bool mono;
  final Color accent;

  static ({String label, Color color}) _badgeFor(String rawExt, Color fallback) {
    final e = rawExt.trim().toLowerCase();
    return switch (e) {
      'txt' || 'log' || 'ini' || 'cfg' || 'conf' =>
        (label: 'TXT', color: const Color(0xFF3B82F6)),
      'md' || 'markdown' || 'rst' || 'org' =>
        (label: 'MD', color: const Color(0xFF7C5CE6)),
      'pdf' => (label: 'PDF', color: const Color(0xFFDF3B42)),
      'zip' || 'tar' || 'gz' || 'xz' || '7z' || 'rar' || 'zst' || 'bz2' =>
        (label: 'ZIP', color: const Color(0xFFE58E1A)),
      'png' || 'jpg' || 'jpeg' || 'webp' || 'gif' || 'svg' || 'bmp' || 'avif' =>
        (label: 'IMG', color: const Color(0xFF10B981)),
      'mp4' || 'mkv' || 'webm' || 'mov' || 'avi' =>
        (label: 'MP4', color: const Color(0xFFE64872)),
      'mp3' || 'flac' || 'wav' || 'ogg' || 'opus' || 'm4a' =>
        (label: 'AUD', color: const Color(0xFFC04CE6)),
      'sh' || 'bash' || 'zsh' || 'fish' =>
        (label: 'SH', color: const Color(0xFF22A86B)),
      'py' => (label: 'PY', color: const Color(0xFF2B9AD8)),
      'rs' => (label: 'RS', color: const Color(0xFFE06338)),
      'dart' => (label: 'DART', color: const Color(0xFF0175C2)),
      'ts' || 'tsx' => (label: 'TS', color: const Color(0xFF3178C6)),
      'js' || 'jsx' => (label: 'JS', color: const Color(0xFFD9A520)),
      'c' || 'h' || 'cpp' || 'hpp' || 'go' || 'zig' || 'json' || 'toml' || 'yaml' || 'yml' =>
        (label: e.length <= 4 ? e.toUpperCase() : 'CODE', color: const Color(0xFF0EA5C6)),
      _ => (
        label: e.isEmpty ? 'FILE' : (e.length > 4 ? e.substring(0, 4).toUpperCase() : e.toUpperCase()),
        color: e.isEmpty ? const Color(0xFF64748B) : fallback,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final badge = _badgeFor(extension, accent);
    final w = iconSize * 0.78;
    final h = iconSize * 0.94;
    return SizedBox(
      width: iconSize,
      height: iconSize,
      child: Center(
        child: SizedBox(
          width: w,
          height: h,
          child: CustomPaint(
            painter: _FoldedDocumentPainter(
              badgeColor: badge.color,
              mono: mono,
            ),
            child: Align(
              alignment: const Alignment(0, 0.74),
              child: Container(
                width: w * 0.82,
                padding: const EdgeInsets.symmetric(vertical: 1.5),
                decoration: BoxDecoration(
                  color: badge.color,
                  borderRadius: BorderRadius.circular(mono ? 0 : 3.5),
                ),
                child: Text(
                  badge.label,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.clip,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: (h * 0.165).clamp(7.5, 11.0),
                    fontWeight: FontWeight.w800,
                    height: 1.0,
                    letterSpacing: 0.2,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FoldedDocumentPainter extends CustomPainter {
  const _FoldedDocumentPainter({
    required this.badgeColor,
    required this.mono,
  });

  final Color badgeColor;
  final bool mono;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final fold = w * 0.28;
    final r = mono ? 0.0 : w * 0.11;

    final page = Path()
      ..moveTo(r, 0)
      ..lineTo(w - fold, 0)
      ..lineTo(w, fold)
      ..lineTo(w, h - r)
      ..quadraticBezierTo(w, h, w - r, h)
      ..lineTo(r, h)
      ..quadraticBezierTo(0, h, 0, h - r)
      ..lineTo(0, r)
      ..quadraticBezierTo(0, 0, r, 0)
      ..close();

    // Soft drop shadow
    canvas.drawShadow(page, const Color(0x66000000), 4.0, false);

    // Paper gradient fill
    final fillPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[Color(0xFFFFFFFF), Color(0xFFE6ECF5)],
      ).createShader(Rect.fromLTWH(0, 0, w, h));
    canvas.drawPath(page, fillPaint);

    // Subtle crisp border
    canvas.drawPath(
      page,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = const Color(0x330F172A),
    );

    // Folded dog-ear flap + shadow
    final flap = Path()
      ..moveTo(w - fold, 0)
      ..lineTo(w, fold)
      ..lineTo(w - fold, fold)
      ..close();
    canvas.drawPath(
      Path()
        ..moveTo(w - fold, fold)
        ..lineTo(w, fold)
        ..lineTo(w, fold + fold * 0.35)
        ..lineTo(w - fold * 0.85, fold + fold * 0.18)
        ..close(),
      Paint()..color = const Color(0x220F172A),
    );
    canvas.drawPath(flap, Paint()..color = const Color(0xFFD2DCEB));

    // Faint document text lines
    final lineH = (h * 0.036).clamp(1.2, 2.4);
    final lineSpecs = <(double, double, Color)>[
      (0.24, 0.44, badgeColor.withValues(alpha: 0.42)),
      (0.35, 0.72, const Color(0x40475569)),
      (0.45, 0.62, const Color(0x33475569)),
      (0.55, 0.48, const Color(0x2B475569)),
    ];
    for (final (yf, wf, col) in lineSpecs) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(w * 0.14, h * yf, w * wf, lineH),
          Radius.circular(lineH * 0.5),
        ),
        Paint()..color = col,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _FoldedDocumentPainter old) =>
      old.badgeColor != badgeColor || old.mono != mono;
}
