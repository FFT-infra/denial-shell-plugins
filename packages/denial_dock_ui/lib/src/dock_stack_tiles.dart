import 'dart:async' show unawaited;
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:denial_design/kit_glass.dart';
import 'package:denial_design/kit_material.dart' show KitEdges, KitTier;
import 'package:denial_design/kit_sdf.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_module_engine/kit_module_schema.dart'
    show
        ShellDragPayload,
        ShellDragPayloadKind,
        ShellDragPoint,
        ShellDragRect,
        shellCrossSurfaceDragBus;
import 'package:denial_services/outbound_drag.dart' show ShellOutboundDrag;
import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show HardwareKeyboard;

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

typedef _FanPlateColours = ({
  Color fill,
  Color openDiscFill,
  Color ink,
  Color edge,
  Color outerEdge,
  Color sheen,
  double frost,
});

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
    this.fanFactor = 1,
    this.pileLayer,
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

  /// Continuous morph (`0` = landed Dock pile card, `1` = elevated Fan card)
  /// so cover cards match `DockStackIcon` seamlessly at hand-off.
  final double fanFactor;

  /// Pile depth (`0..2`) for cover rows that land directly onto `DockStackIcon`.
  final int? pileLayer;

  /// A left-leaning fan keeps its previews on the left, so the card leads.
  final bool iconLeading;

  /// The row's turn, in radians.
  final double tilt;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<double>(
    valueListenable: kitGlassFrost,
    builder: (context, _, _) {
      final colours = dockStackPlateColours(context, theme, hover);
      final rawCard = row.entry == null
          ? _openMark(context, colours)
          : cardOpacity < 0.999
          ? Opacity(opacity: cardOpacity.clamp(0.0, 1.0), child: _previewCard())
          : _previewCard();
      final name = _labelPill(context, colours);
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
    },
  );

  static void _fallbackStroke(
    Canvas canvas,
    Size size,
    double radius,
    Color color,
    double width, {
    required bool outside,
  }) {
    if (color.a <= 0 || width <= 0) return;
    final delta = outside ? width / 2 : -width / 2;
    final rect = (Offset.zero & size).inflate(delta);
    final r = math.max(0.0, radius + delta);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(r)),
      Paint()
        ..isAntiAlias = true
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = width,
    );
  }

  /// Wraps a pill or circular button in analytically anti-aliased macOS
  /// Liquid Glass without placing a `Border.all` inside `ClipRRect` (which
  /// produces stair-stepped jaggies under `Transform.rotate`).
  Widget _glassCapsule(
    BuildContext context, {
    required BorderRadius borderRadius,
    required double radiusScalar,
    required Color fill,
    required Color sheen,
    required Color edge,
    required Color outerEdge,
    required double frost,
    required double opacity,
    required Widget child,
  }) {
    final alpha = opacity.clamp(0.0, 1.0).toDouble();
    if (alpha <= 0.005) return const SizedBox.shrink();
    final style = KitStyle.of(context);
    final blurEnabled =
        theme.backdropBlurEnabled &&
        theme.transparencyMode != ShellTransparencyMode.off &&
        style.surfaceMode != KitSurfaceMode.solid;
    final scaledFill = fill.withValues(alpha: fill.a * alpha);
    final scaledSheen = sheen.withValues(alpha: sheen.a * alpha);
    final scaledEdge = edge.withValues(alpha: edge.a * alpha);
    final scaledOuterEdge = outerEdge.withValues(alpha: outerEdge.a * alpha);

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
      ),
      child: child,
    );
    if (alpha < 0.999) {
      foreground = Opacity(opacity: alpha, child: foreground);
    }

    final Widget clippedBody;
    if (blurEnabled && alpha > 0.02) {
      final sigma = (13.0 + 5.0 * frost) * alpha;
      final filter = style.surfaceMode == KitSurfaceMode.liquidGlass
          ? KitGlass.liquidGlassFilterFor(
              theme,
              sigma: sigma,
              cornerRadius: radiusScalar,
              tier: KitTier.dock,
              useSystemGlass: style.usesSystemGlass,
              strength: alpha,
            )
          : KitGlass.filterFor(
              theme,
              sigma: sigma,
              saturation: 1.0 + 0.25 * alpha,
              cornerRadius: radiusScalar,
            );
      final Widget backdrop = BackdropFilter(
        filterConfig: filter,
        blendMode: ui.BlendMode.srcOver,
        child: const SizedBox.expand(),
      );
      clippedBody = ClipRRect(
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
      clippedBody = ClipRRect(borderRadius: borderRadius, child: foreground);
    }

    // Analytical SDF outer structural hairline (0.55pt) + specular inner rim
    // drawn OUTSIDE the ClipRRect so rotated capsules stay silky smooth.
    final Widget outerRim = IgnorePointer(
      child: KitSdfSurface(
        radius: radiusScalar,
        continuous: false,
        fill: const Color(0x00000000),
        strokeColor: scaledOuterEdge,
        strokeWidth: 0.55,
        outside: true,
        edges: KitEdges.all,
        tail: 0,
        reach: 0,
        fallback: (canvas, size) => _fallbackStroke(
          canvas,
          size,
          radiusScalar,
          scaledOuterEdge,
          0.55,
          outside: true,
        ),
      ),
    );
    final Widget innerRim = IgnorePointer(
      child: KitSdfSurface(
        radius: radiusScalar,
        continuous: false,
        fill: const Color(0x00000000),
        strokeColor: scaledEdge,
        strokeWidth: 0.85,
        outside: false,
        edges: KitEdges.specular,
        tail: 0.10,
        reach: 5.0,
        fallback: (canvas, size) => _fallbackStroke(
          canvas,
          size,
          radiusScalar,
          scaledEdge,
          0.75,
          outside: false,
        ),
      ),
    );

    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: RoundedRectangleBorder(borderRadius: borderRadius),
        shadows: dockStackPlateShadow(theme, opacity: alpha),
      ),
      child: Stack(
        fit: StackFit.passthrough,
        clipBehavior: Clip.none,
        children: <Widget>[
          clippedBody,
          Positioned.fill(child: innerRim),
          Positioned.fill(child: outerRim),
        ],
      ),
    );
  }

  /// The name on its own pre-measured Liquid Glass capsule beside the card.
  Widget _labelPill(BuildContext context, _FanPlateColours colours) {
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
          context,
          borderRadius: BorderRadius.circular(r),
          radiusScalar: r,
          fill: fill,
          sheen: colours.sheen,
          edge: dropTarget ? theme.kitAccent : colours.edge,
          outerEdge: dropTarget ? theme.kitAccent : colours.outerEdge,
          frost: colours.frost,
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

  /// The round Liquid Glass Open-in-Files button on the fan's top row (`58pt`).
  Widget _openMark(BuildContext context, _FanPlateColours colours) {
    final discRadius = kitStyle.value.disc(DockStackFan.openSize);
    return SizedBox.square(
      dimension: DockStackFan.thumbSize,
      child: Center(
        child: SizedBox.square(
          dimension: DockStackFan.openSize,
          child: _glassCapsule(
            context,
            borderRadius: discRadius,
            radiusScalar: DockStackFan.openSize / 2,
            fill: colours.openDiscFill,
            sheen: colours.sheen,
            edge: colours.edge,
            outerEdge: colours.outerEdge,
            frost: colours.frost,
            opacity: cardOpacity,
            child: Transform.rotate(
              angle: -tilt,
              child: Transform.flip(
                flipX: iconLeading,
                child: Padding(
                  padding: const EdgeInsets.all(14.0),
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

  Widget _withPileDim(Widget art, bool dark) {
    final layer = pileLayer;
    final f = fanFactor.clamp(0.0, 1.0);
    if (layer == null || layer <= 0 || f >= 0.995) return art;
    final dim = DockStackPalette.pileDimColor(layer, dark: dark);
    if (dim == null) return art;
    final scaled = dim.withValues(alpha: dim.a * (1.0 - f));
    return Stack(
      fit: StackFit.passthrough,
      children: <Widget>[
        art,
        Positioned.fill(child: ColoredBox(color: scaled)),
      ],
    );
  }

  /// The preview card: macOS white-framed rounded thumbnail card with soft
  /// drop shadow and high-quality rotated sampling, morphing seamlessly into
  /// `DockStackIcon`'s frameless pile card as [fanFactor] reaches `0`.
  Widget _previewCard() {
    final dark = theme.brightness == Brightness.dark;
    final f = fanFactor.clamp(0.0, 1.0);
    final thumbPath = row.thumbnail;
    if (thumbPath != null && !(row.entry?.isDirectory ?? false)) {
      final ratio = (DockStackThumbs.aspectRatioCached(thumbPath) ?? 1.0)
          .clamp(0.45, 2.2);
      final maxSlot = DockStackFan.thumbSize - 2.0 * f;
      final w = ratio >= 1.0 ? maxSlot : maxSlot * ratio;
      final h = ratio >= 1.0 ? maxSlot / ratio : maxSlot;
      final outerPad = 1.0 * f;
      final framePad = 2.0 * f;
      final pileRadius = math.max(3.5, math.min(w, h) * 0.13);
      final fanRadius = kitStyle.value.radius(theme, 7);
      final outerRadius = pileRadius + (fanRadius - pileRadius) * f;
      final innerRadius = math.max(2.0, outerRadius - framePad);
      final frameColor = dark
          ? const Color(0xFF2E3038)
          : const Color(0xFFFFFFFF);
      final pileBorder = dark
          ? Colors.white.withValues(alpha: 0.24)
          : Colors.black.withValues(alpha: 0.14);
      final fanRim = dark
          ? Colors.white.withValues(alpha: 0.16)
          : Colors.black.withValues(alpha: 0.11);
      final outerRim = Color.lerp(pileBorder, fanRim, f)!;
      final borderWidth = 0.85 + (0.55 - 0.85) * f;
      final image = Image.file(
        File(thumbPath),
        key: ValueKey<String>(
          '$thumbPath:${DockStackThumbs.revisionFor(thumbPath)}',
        ),
        width: math.max(1.0, w - framePad * 2),
        height: math.max(1.0, h - framePad * 2),
        fit: BoxFit.cover,
        filterQuality: FilterQuality.high,
        cacheWidth: (DockStackFan.thumbSize * 3).round(),
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => _fallbackCard(),
      );
      return SizedBox(
        width: DockStackFan.thumbSize,
        height: DockStackFan.thumbSize,
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(outerPad),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: frameColor,
                borderRadius: BorderRadius.circular(outerRadius),
                border: Border.all(color: outerRim, width: borderWidth),
                boxShadow: dockStackCardShadow(theme, fanFactor: f),
              ),
              child: Padding(
                padding: EdgeInsets.all(framePad),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(innerRadius),
                  child: _withPileDim(image, dark),
                ),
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
      final w = DockStackFan.thumbSize * (0.75 + (0.82 - 0.75) * f);
      final pileRadius = math.max(3.5, math.min(w, DockStackFan.thumbSize) * 0.13);
      final fanRadius = kitStyle.value.radius(theme, 6);
      final radius = BorderRadius.circular(
        pileRadius + (fanRadius - pileRadius) * f,
      );
      return SizedBox(
        width: DockStackFan.thumbSize,
        height: DockStackFan.thumbSize,
        child: Center(
          child: Container(
            width: w,
            height: DockStackFan.thumbSize,
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(
                color: Colors.black.withValues(alpha: 0.12),
                width: 0.75,
              ),
              boxShadow: dockStackCardShadow(theme, fanFactor: f),
            ),
            child: ClipRRect(
              borderRadius: radius,
              child: _withPileDim(
                DockTextPreviewCard(
                  snippet: textSnippet,
                  extension: entry.extension,
                  size: DockStackFan.thumbSize,
                ),
                dark,
              ),
            ),
          ),
        ),
      );
    }
    return _fallbackCard();
  }

  Widget _fallbackCard() {
    final dark = theme.brightness == Brightness.dark;
    final entry = row.entry;
    final slot = DockStackFan.thumbSize;
    final f = fanFactor.clamp(0.0, 1.0);
    final layer = pileLayer;
    final pileAlpha = layer == null ? 1.0 : (1.0 - 0.10 * layer).clamp(0.72, 1.0);
    final framelessAlpha = pileAlpha + (1.0 - pileAlpha) * f;
    if (entry != null && entry.isDirectory) {
      Widget folder = DockFolderIcon(size: slot);
      if (framelessAlpha < 0.995) {
        folder = Opacity(opacity: framelessAlpha, child: folder);
      }
      return SizedBox(
        width: slot,
        height: slot,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: <Widget>[
            if (f > 0.01)
              Positioned(
                left: slot * 0.08,
                right: slot * 0.08,
                top: slot * 0.25,
                bottom: slot * 0.17,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(slot * 0.11),
                    boxShadow: dockStackCardShadow(theme, opacity: f),
                  ),
                ),
              ),
            folder,
          ],
        ),
      );
    }
    if (entry != null && DockMimeIcons.iconPathCached(entry.path) != null) {
      Widget icon = DockStackItemIcon(
        entry: entry,
        thumbnail: null,
        size: slot * (0.92 + 0.08 * f),
      );
      if (framelessAlpha < 0.995) {
        icon = Opacity(opacity: framelessAlpha, child: icon);
      }
      return SizedBox(
        width: slot,
        height: slot,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: <Widget>[
            if (f > 0.01)
              Positioned(
                left: slot * 0.14,
                right: slot * 0.14,
                top: slot * 0.14,
                bottom: slot * 0.14,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(slot * 0.14),
                    boxShadow: dockStackCardShadow(theme, opacity: 0.85 * f),
                  ),
                ),
              ),
            icon,
          ],
        ),
      );
    }
    final docW = slot * DockDocumentCard.aspectRatio;
    final docCard = DockDocumentCard(
      icon: stackFileIcon(entry?.extension ?? ''),
      accent: stackFileColor(entry?.extension ?? ''),
      extension: entry?.extension ?? '',
      size: docW,
    );
    return SizedBox(
      width: slot,
      height: slot,
      child: Center(
        child: Container(
          width: docW,
          height: slot,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            boxShadow: dockStackCardShadow(theme, fanFactor: f),
          ),
          child: layer != null && layer > 0 && f < 0.995
              ? ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: _withPileDim(docCard, dark),
                )
              : docCard,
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
              DockStackEntryDragWrapper(
                entry: entry,
                child: DockMenuSubmenuRow(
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
                ),
              )
            else
              DockStackEntryDragWrapper(
                entry: entry,
                child: DockMenuRow(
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

/// Non-intrusive drag-out wrapper for List-mode Dock Stack rows and nested
/// directory submenu rows, preserving click/hover/submenu interactions while
/// launching a unified `'dock.stack'` cross-surface drag past a 6px threshold.
class DockStackEntryDragWrapper extends StatefulWidget {
  const DockStackEntryDragWrapper({
    required this.entry,
    required this.child,
    this.panelBoundsOf,
    super.key,
  });

  final DockStackEntry entry;
  final Widget child;
  final ShellDragRect? Function()? panelBoundsOf;

  @override
  State<DockStackEntryDragWrapper> createState() =>
      _DockStackEntryDragWrapperState();
}

class _DockStackEntryDragWrapperState extends State<DockStackEntryDragWrapper> {
  int? _pointerId;
  Offset _downGlobal = Offset.zero;
  Offset? _grabOffset;
  Size? _rowSize;
  bool _dragging = false;

  ShellDragRect? _resolvePanelBounds() {
    final explicit = widget.panelBoundsOf?.call();
    if (explicit != null) return explicit;
    final ro = context.findRenderObject();
    if (ro is RenderBox && ro.hasSize) {
      final tl = ro.localToGlobal(Offset.zero);
      return ShellDragRect(
        left: tl.dx,
        top: tl.dy,
        width: ro.size.width,
        height: ro.size.height,
      );
    }
    return null;
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerDown: (e) {
      if (e.buttons != kPrimaryButton) return;
      _pointerId = e.pointer;
      _downGlobal = e.position;
      _dragging = false;
      final ro = context.findRenderObject();
      if (ro is RenderBox && ro.hasSize) {
        final tl = ro.localToGlobal(Offset.zero);
        _rowSize = ro.size;
        _grabOffset = e.position - tl;
      } else {
        _rowSize = null;
        _grabOffset = null;
      }
    },
    onPointerMove: (e) {
      if (_pointerId != e.pointer) return;
      final kb = HardwareKeyboard.instance;
      final copyMod = kb.isAltPressed || kb.isControlPressed;
      if (!_dragging) {
        if ((e.position - _downGlobal).distance < 6.0) return;
        _dragging = true;
        final entry = widget.entry;
        final isImg = ShellOutboundDrag.isImagePath(entry.path);
        shellCrossSurfaceDragBus.beginDrag(
          ShellDragPayload(
            kind: ShellDragPayloadKind.file,
            id: entry.path,
            sourceSurfaceId: 'dock.stack',
            label: entry.name,
            iconName: entry.isDirectory ? 'folder' : (isImg ? 'photo' : 'doc'),
            extra: <String, Object?>{
              if (_grabOffset != null) 'grabOffsetDx': _grabOffset!.dx,
              if (_grabOffset != null) 'grabOffsetDy': _grabOffset!.dy,
              if (_rowSize != null) 'sourceWidth': _rowSize!.width,
              if (_rowSize != null) 'sourceHeight': _rowSize!.height,
              'paths': <String>[entry.path],
              'isDirectory': entry.isDirectory,
              if (isImg) 'thumbnailPath': entry.path,
              'count': 1,
            },
          ),
          ShellDragPoint(e.position.dx, e.position.dy),
          origin: ShellDragPoint(_downGlobal.dx, _downGlobal.dy),
          sourceBounds: _resolvePanelBounds(),
          yieldMargin: 10.0,
          copyModifierActive: copyMod,
        );
        return;
      }
      shellCrossSurfaceDragBus.setCopyModifierActive(copyMod);
      shellCrossSurfaceDragBus.updatePointer(
        ShellDragPoint(e.position.dx, e.position.dy),
      );
    },
    onPointerUp: (e) {
      if (_pointerId != e.pointer) return;
      final wasDragging = _dragging;
      _pointerId = null;
      _dragging = false;
      if (wasDragging && !shellCrossSurfaceDragBus.isNativeHandoffActive) {
        shellCrossSurfaceDragBus.endDrag(commit: true);
      }
    },
    onPointerCancel: (e) {
      if (_pointerId != e.pointer) return;
      final wasDragging = _dragging;
      _pointerId = null;
      _dragging = false;
      if (wasDragging && !shellCrossSurfaceDragBus.isNativeHandoffActive) {
        shellCrossSurfaceDragBus.cancelDrag();
      }
    },
    child: widget.child,
  );
}
