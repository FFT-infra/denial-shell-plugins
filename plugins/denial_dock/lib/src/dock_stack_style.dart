import 'dart:math' as math;

import 'package:flutter/material.dart' show Colors, Icons;
import 'package:flutter/widgets.dart';

/// Modular macOS Tahoe Liquid Glass palette for Dock Stack Fan pills, the top
/// "Open in Files" circular disc, the open-state `v` chevron squircle, and
/// closed-pile depth shading.
class DockStackPalette {
  const DockStackPalette({
    required this.pillFill,
    required this.pillInk,
    required this.pillEdge,
    required this.pillSheenTop,
    required this.openFill,
    required this.openEdge,
    required this.openInk,
  });

  final Color pillFill;
  final Color pillInk;
  final Color pillEdge;
  final Color pillSheenTop;
  final Color openFill;
  final Color openEdge;
  final Color openInk;

  static const DockStackPalette light = DockStackPalette(
    pillFill: Color(0xA6E4E5EC),
    pillInk: Color(0xF0121215),
    pillEdge: Color(0xB8FFFFFF),
    pillSheenTop: Color(0x38FFFFFF),
    openFill: Color(0x9ED8DCE5),
    openEdge: Color(0xC2FFFFFF),
    openInk: Color(0xEB141417),
  );

  static const DockStackPalette dark = DockStackPalette(
    pillFill: Color(0xAD2A2A2F),
    pillInk: Color(0xF7F8F7FC),
    pillEdge: Color(0x42FFFFFF),
    pillSheenTop: Color(0x18FFFFFF),
    openFill: Color(0xA644454B),
    openEdge: Color(0x4DFFFFFF),
    openInk: Color(0xF5FFFFFF),
  );

  static DockStackPalette of({required bool dark}) =>
      dark ? DockStackPalette.dark : light;

  /// Progressive depth scrim painted over deeper cards (`index >= 1`) in a
  /// closed Dock stack pile so even identical white pages separate cleanly into
  /// three distinct stepped layers.
  static Color? pileDimColor(int index, {required bool dark}) {
    if (index <= 0) return null;
    final alpha = dark
        ? math.min(0.32, 0.13 * index)
        : math.min(0.18, 0.065 * index);
    return (dark ? const Color(0xFF0A0A0E) : const Color(0xFF5A6275))
        .withValues(alpha: alpha);
  }
}

/// Resolves macOS-style embossed folder emblems for standard user directories.
abstract final class DockFolderEmblem {
  static IconData? forPath(String? path) {
    if (path == null || path.trim().isEmpty) return null;
    var trimmed = path.trim();
    while (trimmed.length > 1 && trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    final name = trimmed.split('/').last.toLowerCase();
    return switch (name) {
      'downloads' || '下载' => Icons.arrow_circle_down_rounded,
      'documents' || '文档' => Icons.description_outlined,
      'pictures' || 'photos' || '图片' => Icons.photo_outlined,
      'videos' || 'movies' || '视频' => Icons.movie_outlined,
      'music' || '音乐' => Icons.music_note_rounded,
      'desktop' || '桌面' => Icons.desktop_mac_outlined,
      _ => null,
    };
  }
}

/// macOS Finder-style portrait document sheet (`aspectRatio ~0.78`) with a
/// folded top-right dog-ear corner, central file-type glyph, and crisp bottom
/// extension label — used when a file has no raster or text thumbnail so stacks
/// never fall back to an opaque square box.
class DockDocumentCard extends StatelessWidget {
  const DockDocumentCard({
    required this.icon,
    required this.accent,
    required this.extension,
    required this.size,
    super.key,
  });

  static const double aspectRatio = 0.78;

  final IconData icon;
  final Color accent;
  final String extension;
  final double size;

  @override
  Widget build(BuildContext context) {
    final ext = extension.trim().toUpperCase();
    final tag = ext.length > 5 ? ext.substring(0, 5) : ext;
    return CustomPaint(
      painter: _DocumentSheetPainter(accent: accent),
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Align(
            alignment: const Alignment(0, -0.10),
            child: Icon(
              icon,
              size: (size * 0.44).clamp(12.0, 28.0),
              color: accent,
            ),
          ),
          if (tag.isNotEmpty)
            Align(
              alignment: const Alignment(0, 0.72),
              child: Text(
                tag,
                maxLines: 1,
                style: TextStyle(
                  fontSize: (size * 0.145).clamp(5.5, 9.5),
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.35,
                  color: const Color(0xFF5D6472),
                  decoration: TextDecoration.none,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DocumentSheetPainter extends CustomPainter {
  const _DocumentSheetPainter({required this.accent});

  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final fold = math.min(w, h) * 0.24;
    final r = math.max(3.0, math.min(w, h) * 0.11);

    final body = Path()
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

    canvas.drawPath(
      body,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[Color(0xFFFEFEFF), Color(0xFFF1F3F8)],
        ).createShader(Offset.zero & size),
    );

    canvas.drawPath(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = Colors.black.withValues(alpha: 0.12),
    );

    // Folded dog-ear flap at top-right.
    final flap = Path()
      ..moveTo(w - fold, 0)
      ..lineTo(w - fold, fold - r * 0.45)
      ..quadraticBezierTo(w - fold, fold, w - fold + r * 0.45, fold)
      ..lineTo(w, fold)
      ..close();
    canvas.drawPath(
      flap,
      Paint()
        ..color = Color.alphaBlend(
          accent.withValues(alpha: 0.08),
          const Color(0xFFE3E7F0),
        ),
    );
  }

  @override
  bool shouldRepaint(_DocumentSheetPainter old) => old.accent != accent;
}

/// Solid filled macOS Tahoe curved forward/share arrow inside the Fan's top
/// circular "Open in Files" button (`img30`, `userimg03`, `userimg04`).
class DockCurvedOpenArrowPainter extends CustomPainter {
  const DockCurvedOpenArrowPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final path = Path()
      // Tapered bottom-left tail sweeping upward into the shaft.
      ..moveTo(w * 0.20, h * 0.76)
      ..cubicTo(w * 0.19, h * 0.44, w * 0.35, h * 0.33, w * 0.56, h * 0.33)
      // Upper wing of the bold arrowhead.
      ..lineTo(w * 0.56, h * 0.17)
      ..lineTo(w * 0.84, h * 0.44)
      ..lineTo(w * 0.56, h * 0.71)
      // Step back to inner belly of the curved shaft.
      ..lineTo(w * 0.56, h * 0.54)
      ..cubicTo(w * 0.40, h * 0.54, w * 0.29, h * 0.61, w * 0.20, h * 0.76)
      ..close();

    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.fill
        ..isAntiAlias = true,
    );
  }

  @override
  bool shouldRepaint(DockCurvedOpenArrowPainter old) => old.color != color;
}

/// Dual-fillet smooth liquid callout tail geometry (`baseRadius` + `tipRadius`),
/// matching macOS Tahoe Dock tooltips & Grid callouts (`img29_3d95c6ba.png`).
abstract final class DockCalloutPath {
  /// Builds a smooth downward-pointing filleted tail inside `Size(width, height)`
  /// where `y = 0` meets the panel edge seamlessly with tangent continuity.
  static Path smoothTailDown(Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;
    return Path()
      ..moveTo(0, 0)
      ..cubicTo(w * 0.22, 0, cx - w * 0.16, h * 0.92, cx, h)
      ..cubicTo(cx + w * 0.16, h * 0.92, w * 0.78, 0, w, 0)
      ..close();
  }

  static Path smoothTailUp(Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;
    return Path()
      ..moveTo(0, h)
      ..cubicTo(w * 0.22, h, cx - w * 0.16, h * 0.08, cx, 0)
      ..cubicTo(cx + w * 0.16, h * 0.08, w * 0.78, h, w, h)
      ..close();
  }

  static Path smoothTailLeft(Size size) {
    final w = size.width;
    final h = size.height;
    final cy = h / 2;
    return Path()
      ..moveTo(w, 0)
      ..cubicTo(w, h * 0.22, w * 0.08, cy - h * 0.16, 0, cy)
      ..cubicTo(w * 0.08, cy + h * 0.16, w, h * 0.78, w, h)
      ..close();
  }

  static Path smoothTailRight(Size size) {
    final w = size.width;
    final h = size.height;
    final cy = h / 2;
    return Path()
      ..moveTo(0, 0)
      ..cubicTo(0, h * 0.22, w * 0.92, cy - h * 0.16, w, cy)
      ..cubicTo(w * 0.92, cy + h * 0.16, 0, h * 0.78, 0, h)
      ..close();
  }
}
