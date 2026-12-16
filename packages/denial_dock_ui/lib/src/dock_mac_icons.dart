import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:denial_design/kit_glass.dart';
import 'package:denial_design/kit_material.dart' show KitEdges, KitTier;
import 'package:denial_design/kit_sdf.dart';
import 'package:denial_design/kit_style.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/material.dart';

import 'dock_icon_cache.dart';
import 'dock_pile.dart';
import 'dock_stack_style.dart';
import 'dock_text_thumb.dart';
import 'dock_text_thumb_card.dart';

/// The dock's own items drawn the way macOS draws its: full-bleed artwork
/// rather than the accent-tinted rounded tile the Denial look uses.
///
/// A folder becomes a blue folder carrying a pile of its newest files, the
/// trash becomes a glass can, and the launcher becomes the applications tile.

/// One card in a stack icon: the picture to draw, or the type glyph when the
/// file has no thumbnail, and whether the entry is a folder. A folder draws
/// the blue folder at card size, so folders and files sit on the pile at one
/// size and cover one another by order.
class DockStackPreview {
  const DockStackPreview({
    this.path,
    this.filePath,
    this.mimeIconPath,
    this.extension,
    this.aspectRatio,
    this.folder = false,
    this.icon,
    this.color,
  });

  final String? path;
  final String? filePath;
  final String? mimeIconPath;
  final String? extension;

  /// Natural width / height ratio of the preview image, if known.
  final double? aspectRatio;
  final bool folder;
  final IconData? icon;
  final Color? color;
}

/// A folder shown as a stack: the newest files piled upright on a rising spine,
/// matching macOS Tahoe's 3-layer depth stack.
class DockStackIcon extends StatelessWidget {
  const DockStackIcon({
    required this.size,
    required this.previews,
    this.folderPath,
    this.pressed = false,
    super.key,
  });

  final double size;

  /// Cards, newest first.
  final List<DockStackPreview> previews;

  /// Optional directory path used to render embossed system-folder emblems
  /// when empty or displayed as a folder.
  final String? folderPath;

  final bool pressed;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final dark = theme.brightness == Brightness.dark;
    final radius = BorderRadius.circular(size * 0.24);
    final shown = math.min(DockPile.count, previews.length);
    final cardBorder = dark
        ? Colors.white.withValues(alpha: 0.24)
        : Colors.black.withValues(alpha: 0.14);
    return ExcludeSemantics(
      child: AnimatedScale(
        scale: pressed ? 0.91 : 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOutCubic,
        child: SizedBox.square(
        dimension: size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            if (shown == 0)
              Positioned.fill(
                child: DockFolderIcon(size: size, folderPath: folderPath),
              ),
            for (var i = shown - 1; i >= 0; i--)
              () {
                final preview = previews[i];
                final maxEdge = size * DockPile.edge(i);
                final snippet =
                    preview.path == null && preview.filePath != null
                    ? DockTextThumb.snippet(preview.filePath!)
                    : null;
                final hasText = snippet != null;
                final hasImage = preview.path != null;
                final hasMime = !hasImage && !hasText && preview.mimeIconPath != null;
                final isDocSheet =
                    !preview.folder && !hasImage && !hasText && !hasMime;

                final ratio = (preview.aspectRatio ??
                        (hasText
                            ? 0.75
                            : isDocSheet
                            ? DockDocumentCard.aspectRatio
                            : 1.0))
                    .clamp(0.45, 2.2);
                final cardW = ratio >= 1.0 ? maxEdge : maxEdge * ratio;
                final cardH = ratio >= 1.0 ? maxEdge / ratio : maxEdge;
                final cardRadius = math.max(
                  3.5,
                  math.min(cardW, cardH) * 0.13,
                );
                final dim = DockStackPalette.pileDimColor(i, dark: dark);
                final frameless = preview.folder || hasMime;

                Widget art;
                if (preview.folder) {
                  art = DockFolderIcon(size: math.min(cardW, cardH));
                } else if (hasImage) {
                  art = Image.file(
                    File(preview.path!),
                    width: cardW,
                    height: cardH,
                    fit: BoxFit.cover,
                    filterQuality: FilterQuality.high,
                    cacheWidth: (size * 3).round(),
                    gaplessPlayback: true,
                    errorBuilder: (_, _, _) => DockDocumentCard(
                      icon: preview.icon ?? Icons.insert_drive_file_rounded,
                      accent: preview.color ?? theme.kitAccent,
                      extension: preview.extension ?? '',
                      size: math.min(cardW, cardH),
                    ),
                  );
                } else if (hasText) {
                  art = DockTextPreviewCard(
                    snippet: snippet,
                    extension: preview.extension ?? '',
                    size: math.min(cardW, cardH),
                  );
                } else if (hasMime) {
                  art = Image.file(
                    File(preview.mimeIconPath!),
                    width: cardW * 0.92,
                    height: cardH * 0.92,
                    fit: BoxFit.contain,
                    cacheWidth: (size * 2.5).round(),
                    gaplessPlayback: true,
                    errorBuilder: (_, _, _) => DockDocumentCard(
                      icon: preview.icon ?? Icons.insert_drive_file_rounded,
                      accent: preview.color ?? theme.kitAccent,
                      extension: preview.extension ?? '',
                      size: math.min(cardW, cardH),
                    ),
                  );
                } else {
                  art = DockDocumentCard(
                    icon: preview.icon ?? Icons.insert_drive_file_rounded,
                    accent: preview.color ?? theme.kitAccent,
                    extension: preview.extension ?? '',
                    size: math.min(cardW, cardH),
                  );
                }

                if (dim != null && !frameless) {
                  art = Stack(
                    fit: StackFit.expand,
                    children: <Widget>[
                      art,
                      ColoredBox(color: dim),
                    ],
                  );
                }

                return Positioned.fill(
                  child: Transform.translate(
                    offset: Offset(
                      size * DockPile.offset(i).dx,
                      size * (0.02 + DockPile.offset(i).dy),
                    ),
                    child: Align(
                      alignment: Alignment.center,
                      child: SizedBox(
                        width: cardW,
                        height: cardH,
                        child: frameless
                            ? Opacity(
                                opacity: (1.0 - 0.10 * i).clamp(0.72, 1.0),
                                child: Center(child: art),
                              )
                            : DecoratedBox(
                                decoration: BoxDecoration(
                                  color: isDocSheet
                                      ? null
                                      : (dark
                                            ? const Color(0xFF2C2C32)
                                            : const Color(0xFFFFFFFF)),
                                  borderRadius: BorderRadius.circular(
                                    cardRadius,
                                  ),
                                  border: isDocSheet
                                      ? null
                                      : Border.all(
                                          color: cardBorder,
                                          width: 0.85,
                                        ),
                                  boxShadow: <BoxShadow>[
                                    BoxShadow(
                                      color: Colors.black.withValues(
                                        alpha: dark ? 0.44 : 0.26,
                                      ),
                                      blurRadius: math.max(4.0, size * 0.12),
                                      offset: Offset(
                                        0,
                                        math.max(1.5, size * 0.045),
                                      ),
                                    ),
                                  ],
                                ),
                                child: isDocSheet
                                    ? art
                                    : ClipRRect(
                                        borderRadius: BorderRadius.circular(
                                          cardRadius,
                                        ),
                                        child: art,
                                      ),
                              ),
                      ),
                    ),
                  ),
                );
              }(),
            if (pressed)
              Positioned.fill(
                child: ClipRRect(
                  borderRadius: radius,
                  child: const ColoredBox(color: Color(0x1A000000)),
                ),
              ),
          ],
        ),
      ),
      ),
    );
  }
}

/// The tile a stack shows while it is open: a frosted Liquid Glass squircle
/// slightly cresting the Dock's top rim (`1.04×`, `dy = -0.05`) with a crisp
/// rounded chevron pointing toward the Dock (`img30`, `userimg03`).
class DockStackOpenIcon extends StatelessWidget {
  const DockStackOpenIcon({
    required this.size,
    this.quarterTurns = 0,
    super.key,
  });

  final double size;
  final int quarterTurns;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<double>(
    valueListenable: kitGlassFrost,
    builder: (context, _, _) {
      final theme = context.shellTheme;
      final style = KitStyle.of(context);
      final dark = theme.brightness == Brightness.dark;
      final frost = kitEffectiveGlassFrost(KitTier.dock);
      final palette = DockStackPalette.of(dark: dark, frost: frost);
      final boxSize = size * 1.04;
      final cornerRadius = boxSize * 0.245;
      final radii = BorderRadius.circular(cornerRadius);
      final blurEnabled =
          theme.backdropBlurEnabled &&
          theme.transparencyMode != ShellTransparencyMode.off &&
          style.surfaceMode != KitSurfaceMode.solid;
      final shift = switch (quarterTurns % 4) {
        0 => Offset(0, -size * 0.05),
        2 => Offset(0, size * 0.05),
        1 => Offset(size * 0.05, 0),
        _ => Offset(-size * 0.05, 0),
      };
      Widget face = DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radii,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[
              Color.alphaBlend(palette.pillSheenTop, palette.openFill),
              palette.openFill,
            ],
          ),
        ),
        child: Center(
          child: RotatedBox(
            quarterTurns: quarterTurns,
            child: CustomPaint(
              size: Size.square(boxSize * 0.34),
              painter: _OpenChevronPainter(palette.openInk),
            ),
          ),
        ),
      );
      if (blurEnabled) {
        final sigma = 12.0 + 4.0 * frost;
        final filter = style.surfaceMode == KitSurfaceMode.liquidGlass
            ? KitGlass.liquidGlassFilterFor(
                theme,
                sigma: sigma,
                cornerRadius: cornerRadius,
                tier: KitTier.dock,
                useSystemGlass: style.usesSystemGlass,
              )
            : KitGlass.filterFor(
                theme,
                sigma: sigma,
                saturation: 1.25,
                cornerRadius: cornerRadius,
              );
        face = ClipRRect(
          borderRadius: radii,
          child: BackdropFilter(
            filterConfig: filter,
            blendMode: ui.BlendMode.srcOver,
            child: face,
          ),
        );
      } else {
        face = ClipRRect(borderRadius: radii, child: face);
      }
      final Widget innerRim = IgnorePointer(
        child: KitSdfSurface(
          radius: cornerRadius,
          continuous: false,
          fill: const Color(0x00000000),
          strokeColor: palette.openEdge,
          strokeWidth: 0.90,
          outside: false,
          edges: KitEdges.specular,
          tail: 0.12,
          reach: 5.5,
          fallback: (canvas, s) => _strokeRRect(
            canvas,
            s,
            cornerRadius,
            palette.openEdge,
            0.80,
            outside: false,
          ),
        ),
      );
      final Widget outerRim = IgnorePointer(
        child: KitSdfSurface(
          radius: cornerRadius,
          continuous: false,
          fill: const Color(0x00000000),
          strokeColor: palette.openOuterEdge,
          strokeWidth: 0.55,
          outside: true,
          edges: KitEdges.all,
          tail: 0,
          reach: 0,
          fallback: (canvas, s) => _strokeRRect(
            canvas,
            s,
            cornerRadius,
            palette.openOuterEdge,
            0.55,
            outside: true,
          ),
        ),
      );
      return SizedBox.square(
        dimension: size,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: <Widget>[
            Transform.translate(
              offset: shift,
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  shape: RoundedRectangleBorder(borderRadius: radii),
                  shadows: <BoxShadow>[
                    BoxShadow(
                      color: Colors.black.withValues(alpha: dark ? 0.30 : 0.14),
                      blurRadius: math.max(6.0, size * 0.16),
                      offset: const Offset(0, 2.5),
                    ),
                  ],
                ),
                child: SizedBox.square(
                  dimension: boxSize,
                  child: Stack(
                    fit: StackFit.passthrough,
                    clipBehavior: Clip.none,
                    children: <Widget>[
                      face,
                      Positioned.fill(child: innerRim),
                      Positioned.fill(child: outerRim),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    },
  );

  static void _strokeRRect(
    Canvas canvas,
    Size size,
    double radius,
    Color color,
    double width, {
    required bool outside,
  }) {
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
}

class _OpenChevronPainter extends CustomPainter {
  const _OpenChevronPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final path = Path()
      ..moveTo(w * 0.14, h * 0.32)
      ..lineTo(w * 0.50, h * 0.68)
      ..lineTo(w * 0.86, h * 0.32);
    canvas.drawPath(
      path,
      Paint()
        ..isAntiAlias = true
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(2.2, w * 0.15)
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_OpenChevronPainter old) => old.color != color;
}

/// The blue folder on its own, for a stack row that is a folder: macOS draws
/// it at the same size as a file card, so folders and files cover one another
/// in the fan.
class DockFolderIcon extends StatelessWidget {
  const DockFolderIcon({required this.size, this.folderPath, super.key});

  final double size;
  final String? folderPath;

  @override
  Widget build(BuildContext context) {
    final emblem = DockFolderEmblem.forPath(folderPath);
    final accent = context.shellTheme.kitAccent;
    return SizedBox.square(
      dimension: size,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          DockCachedVectorIcon(
            cacheKey: ('folder', accent.toARGB32()),
            size: size,
            painter: _FolderPainter(accent),
          ),
          if (emblem != null)
            Align(
              alignment: const Alignment(0, 0.16),
              child: Icon(
                emblem,
                size: size * 0.34,
                color: const Color(0xFF1E5EB8).withValues(alpha: 0.42),
              ),
            ),
        ],
      ),
    );
  }
}

/// The macOS-style blue folder with layered backplate, soft drop shadow, and
/// crisp top specular bevel.
class _FolderPainter extends CustomPainter {
  const _FolderPainter(this.accent);

  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final r = Radius.circular(w * 0.11);

    // Backplate + ear tab (slightly deeper sky blue so the front flap pops).
    final backRect = RRect.fromLTRBR(
      w * 0.06,
      h * 0.21,
      w * 0.94,
      h * 0.84,
      r,
    );
    final tabRect = RRect.fromLTRBR(
      w * 0.08,
      h * 0.14,
      w * 0.48,
      h * 0.34,
      Radius.circular(w * 0.07),
    );
    final backPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color.lerp(const Color(0xFF5CA6F4), accent, 0.10)!,
          Color.lerp(const Color(0xFF3E89E3), accent, 0.12)!,
        ],
      ).createShader(Rect.fromLTWH(0, h * 0.14, w, h * 0.70));

    // Soft ambient shadow under the folder.
    final bodyRect = RRect.fromLTRBR(
      w * 0.05,
      h * 0.25,
      w * 0.95,
      h * 0.87,
      r,
    );
    canvas.drawRRect(
      bodyRect.shift(Offset(0, h * 0.03)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.18)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, math.max(1.5, w * 0.05)),
    );

    canvas.drawRRect(tabRect, backPaint);
    canvas.drawRRect(backRect, backPaint);

    // Subtle paper sheet peeking between backplate and front flap.
    canvas.drawRRect(
      RRect.fromLTRBR(
        w * 0.10,
        h * 0.23,
        w * 0.90,
        h * 0.34,
        Radius.circular(w * 0.04),
      ),
      Paint()..color = Colors.white.withValues(alpha: 0.72),
    );

    // Front flap with luminous macOS gradient.
    final body = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color.lerp(const Color(0xFF81C2FB), accent, 0.06)!,
          Color.lerp(const Color(0xFF4CA0F2), accent, 0.10)!,
          Color.lerp(const Color(0xFF3586E8), accent, 0.12)!,
        ],
        stops: const [0.0, 0.55, 1.0],
      ).createShader(Rect.fromLTWH(0, h * 0.25, w, h * 0.62));
    canvas.drawRRect(bodyRect, body);

    // Top specular rim along the front flap for authentic Tahoe glass depth.
    canvas.drawRRect(
      bodyRect.deflate(0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.75, w * 0.016)
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: 0.55),
            Colors.white.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 0.35],
        ).createShader(bodyRect.outerRect),
    );
  }

  @override
  bool shouldRepaint(_FolderPainter old) => old.accent != accent;
}

/// A macOS trash can: an open can of frosted glass, with what was thrown
/// away standing out of it once it holds anything.
class DockTrashIcon extends StatelessWidget {
  const DockTrashIcon({
    required this.size,
    this.pressed = false,
    this.full = false,
    super.key,
  });

  final double size;
  final bool pressed;

  /// Whether the can holds something. macOS draws an empty can as bare glass
  /// and a used one with its contents standing out of it.
  final bool full;

  @override
  Widget build(BuildContext context) {
    return DockCachedVectorIcon(
      cacheKey: ('trash', pressed, full),
      size: size,
      painter: _TrashPainter(pressed, full),
    );
  }
}

class _TrashPainter extends CustomPainter {
  const _TrashPainter(this.pressed, this.full);

  final bool pressed;
  final bool full;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    // An open can of frosted glass, a little narrower at its foot, with a
    // bright rim. The plate shows through it, as it does through the real
    // one.
    final body = Path()
      ..moveTo(w * 0.17, h * 0.17)
      ..lineTo(w * 0.83, h * 0.17)
      ..lineTo(w * 0.775, h * 0.85)
      ..quadraticBezierTo(w * 0.765, h * 0.93, w * 0.68, h * 0.93)
      ..lineTo(w * 0.32, h * 0.93)
      ..quadraticBezierTo(w * 0.235, h * 0.93, w * 0.225, h * 0.85)
      ..close();
    final area = Rect.fromLTWH(0, h * 0.13, w, h * 0.80);

    if (full) {
      // What was thrown away stands out of the can's mouth; the part
      // inside shows dimly through the glass drawn over it.
      void scrap(List<double> points, Color colour) {
        final path = Path()..moveTo(w * points[0], h * points[1]);
        for (var k = 2; k < points.length; k += 2) {
          path.lineTo(w * points[k], h * points[k + 1]);
        }
        canvas.drawPath(path..close(), Paint()..color = colour);
      }

      scrap(const [0.24, 0.30, 0.30, 0.07, 0.46, 0.12, 0.44, 0.34],
          const Color(0xFFB9BCC4));
      scrap(const [0.40, 0.34, 0.50, 0.05, 0.66, 0.16, 0.60, 0.36],
          const Color(0xFFF2B63C));
      scrap(const [0.56, 0.34, 0.70, 0.09, 0.80, 0.20, 0.72, 0.36],
          const Color(0xFF4AA8E8));
    }

    canvas.drawPath(
      body,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            Color(0xD9F4F5F7),
            Color(0xB3DCDEE3),
            Color(0xC7EEF0F3),
            Color(0xD9FAFAFB),
          ],
          stops: [0, 0.38, 0.72, 1],
        ).createShader(area),
    );
    // Shade toward the foot, where the glass is thickest.
    canvas.drawPath(
      body,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x00000000), Color(0x1F3C4048)],
        ).createShader(area),
    );
    canvas.drawPath(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1, w * 0.016)
        ..strokeJoin = StrokeJoin.round
        ..color = const Color(0x40585C66),
    );
    final rim = RRect.fromLTRBR(
      w * 0.145,
      h * 0.135,
      w * 0.855,
      h * 0.205,
      Radius.circular(h * 0.035),
    );
    canvas.drawRRect(rim, Paint()..color = const Color(0xF2FDFDFE));
    canvas.drawRRect(
      rim,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1, w * 0.014)
        ..color = const Color(0x4D585C66),
    );
    if (pressed) {
      canvas.drawRRect(
        RRect.fromLTRBR(
          w * 0.10,
          h * 0.12,
          w * 0.90,
          h * 0.90,
          Radius.circular(w * 0.2),
        ),
        Paint()..color = const Color(0x1F000000),
      );
    }
  }

  @override
  bool shouldRepaint(_TrashPainter old) =>
      old.pressed != pressed || old.full != full;
}

/// The launcher as macOS draws it now: a search field over six tinted
/// squares on a pale tile.
class DockLaunchpadIcon extends StatelessWidget {
  const DockLaunchpadIcon({
    required this.size,
    this.pressed = false,
    super.key,
  });

  final double size;
  final bool pressed;

  @override
  Widget build(BuildContext context) {
    return DockCachedVectorIcon(
      cacheKey: ('launchpad', pressed),
      size: size,
      painter: _LaunchpadPainter(pressed),
    );
  }
}

class _LaunchpadPainter extends CustomPainter {
  const _LaunchpadPainter(this.pressed);

  final bool pressed;

  static const List<Color> _tints = [
    Color(0xFF0A84FF),
    Color(0xFF30D158),
    Color(0xFFFF375F),
    Color(0xFFFF9F0A),
    Color(0xFFBF5AF2),
    Color(0xFF98989D),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final tile = RRect.fromLTRBR(0, 0, w, h, Radius.circular(w * 0.24));
    canvas.save();
    canvas.clipRRect(tile);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, h),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFCFCFE), Color(0xFFE7E9EF)],
        ).createShader(Rect.fromLTWH(0, 0, w, h)),
    );
    // A search field over two rows of three applications.
    canvas.drawRRect(
      RRect.fromLTRBR(
        w * 0.17,
        h * 0.225,
        w * 0.83,
        h * 0.36,
        Radius.circular(h * 0.0675),
      ),
      Paint()..color = const Color(0xFFD6D7DC),
    );
    final glass = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1, w * 0.022)
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFFFFFFFF);
    canvas.drawCircle(Offset(w * 0.255, h * 0.287), w * 0.027, glass);
    canvas.drawLine(
      Offset(w * 0.276, h * 0.308),
      Offset(w * 0.295, h * 0.327),
      glass,
    );
    final cell = w * 0.155;
    final gap = w * 0.075;
    final left = (w - cell * 3 - gap * 2) / 2;
    final top = h * 0.455;
    final square = Radius.circular(cell * 0.30);
    for (var i = 0; i < _tints.length; i++) {
      final col = i % 3;
      final row = i ~/ 3;
      canvas.drawRRect(
        RRect.fromLTRBR(
          left + col * (cell + gap),
          top + row * (cell + gap),
          left + col * (cell + gap) + cell,
          top + row * (cell + gap) + cell,
          square,
        ),
        Paint()..color = _tints[i],
      );
    }
    if (pressed) {
      canvas.drawRect(
        Rect.fromLTWH(0, 0, w, h),
        Paint()..color = const Color(0x1F000000),
      );
    }
    canvas.restore();
    canvas.drawRRect(
      tile,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1, w * 0.012)
        ..color = const Color(0x14000000),
    );
  }

  @override
  bool shouldRepaint(_LaunchpadPainter old) => old.pressed != pressed;
}

/// Windows 11 Fluent 4-pane blue Start button icon.
class DockWindowsStartIcon extends StatelessWidget {
  const DockWindowsStartIcon({
    required this.size,
    this.pressed = false,
    super.key,
  });

  final double size;
  final bool pressed;

  @override
  Widget build(BuildContext context) {
    return DockCachedVectorIcon(
      cacheKey: ('win_start', pressed),
      size: size,
      painter: _WindowsStartPainter(pressed),
    );
  }
}

class _WindowsStartPainter extends CustomPainter {
  const _WindowsStartPainter(this.pressed);

  final bool pressed;

  @override
  void paint(Canvas canvas, Size size) {
    final inset = size.width * 0.16;
    final box = size.width - inset * 2;
    final gap = math.max(1.5, box * 0.07);
    final cell = (box - gap) / 2;
    final r = Radius.circular(math.max(1.2, cell * 0.14));
    final shader = const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: <Color>[Color(0xff52c7ff), Color(0xff0078d4)],
    ).createShader(Rect.fromLTWH(inset, inset, box, box));
    final paint = Paint()..shader = shader;
    for (var row = 0; row < 2; row++) {
      for (var col = 0; col < 2; col++) {
        final x = inset + col * (cell + gap);
        final y = inset + row * (cell + gap);
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(x, y, cell, cell), r),
          paint,
        );
      }
    }
    if (pressed) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(inset, inset, box, box),
          const Radius.circular(4),
        ),
        Paint()..color = const Color(0x22000000),
      );
    }
  }

  @override
  bool shouldRepaint(_WindowsStartPainter old) => old.pressed != pressed;
}

/// GNOME Shell "Show Apps" 3×3 crisp monochrome dot grid.
class DockGnomeAppsIcon extends StatelessWidget {
  const DockGnomeAppsIcon({
    required this.size,
    required this.ink,
    this.pressed = false,
    super.key,
  });

  final double size;
  final Color ink;
  final bool pressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _GnomeAppsPainter(ink, pressed)),
    );
  }
}

class _GnomeAppsPainter extends CustomPainter {
  const _GnomeAppsPainter(this.ink, this.pressed);

  final Color ink;
  final bool pressed;

  @override
  void paint(Canvas canvas, Size size) {
    final pad = size.width * 0.22;
    final span = size.width - pad * 2;
    final step = span / 2;
    final r = math.max(2.0, size.width * 0.068);
    final paint = Paint()..color = ink.withValues(alpha: pressed ? 0.68 : 0.92);
    for (var row = 0; row < 3; row++) {
      for (var col = 0; col < 3; col++) {
        canvas.drawCircle(Offset(pad + col * step, pad + row * step), r, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_GnomeAppsPainter old) =>
      old.ink != ink || old.pressed != pressed;
}

/// KDE Plasma 6 Breeze Kickoff launcher glyph (coloured tricolor dots + `>`).
class DockPlasmaStartIcon extends StatelessWidget {
  const DockPlasmaStartIcon({
    required this.size,
    required this.ink,
    required this.accent,
    this.pressed = false,
    super.key,
  });

  final double size;
  final Color ink;
  final Color accent;
  final bool pressed;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: pressed ? accent.withValues(alpha: 0.22) : const Color(0x00000000),
        borderRadius: BorderRadius.circular(6),
      ),
      child: DockCachedVectorIcon(
        cacheKey: ('plasma_start', (pressed ? accent : ink).toARGB32()),
        size: size * 0.62,
        painter: _PlasmaKickoffPainter(ink: pressed ? accent : ink),
      ),
    );
  }
}

class _PlasmaKickoffPainter extends CustomPainter {
  const _PlasmaKickoffPainter({required this.ink});

  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final dots = <(Offset, double, Color)>[
      (Offset(s * 0.27, s * 0.20), s * 0.085, const Color(0xFFFA8865)),
      (Offset(s * 0.16, s * 0.50), s * 0.115, const Color(0xFF63C661)),
      (Offset(s * 0.27, s * 0.80), s * 0.135, const Color(0xFF3DAEE9)),
    ];
    for (final (center, radius, color) in dots) {
      canvas.drawCircle(center, radius, Paint()..color = color);
    }
    final stroke = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.145
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final chevron = Path()
      ..moveTo(s * 0.50, s * 0.17)
      ..lineTo(s * 0.80, s * 0.50)
      ..lineTo(s * 0.50, s * 0.83);
    canvas.drawPath(chevron, stroke);
  }

  @override
  bool shouldRepaint(_PlasmaKickoffPainter old) => old.ink != ink;
}

/// Clean white rounded launcher icon (Cutefish theme).
class DockCutefishLauncherIcon extends StatelessWidget {
  const DockCutefishLauncherIcon({
    required this.size,
    required this.accent,
    this.pressed = false,
    super.key,
  });

  final double size;
  final Color accent;
  final bool pressed;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: pressed ? const Color(0xffe6e8ef) : const Color(0xfffafbff),
        borderRadius: BorderRadius.circular(size * 0.24),
        border: Border.all(color: const Color(0x18000000), width: 0.8),
      ),
      child: Icon(
        Icons.rocket_launch_rounded,
        size: size * 0.54,
        color: const Color(0xff2c3340),
      ),
    );
  }
}
