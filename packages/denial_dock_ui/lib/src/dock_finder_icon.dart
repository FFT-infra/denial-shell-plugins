import 'dart:ui' as ui;

import 'package:denial_design/kit_store.dart';
import 'package:flutter/widgets.dart';

const String _dockFinderStyleStoreKey = 'dockFinderStyle';
const String _dockConfirmEmptyTrashStoreKey = 'dockConfirmEmptyTrash';

/// Whether Linux file managers (`nautilus`, `dolphin`, `thunar`, `nemo`,
/// `pcmanfm`, `files`) render with the classic macOS blue-and-white Finder
/// smiley icon and Finder quick menu entries in the Dock.
///
/// Defaults to `false` so existing system icons remain untouched until opted in.
final ValueNotifier<bool> kitDockFinderStyle = ValueNotifier<bool>(
  kitStore.read()[_dockFinderStyleStoreKey] == true,
);

void setKitDockFinderStyle(bool enabled) {
  if (kitDockFinderStyle.value == enabled) return;
  kitDockFinderStyle.value = enabled;
  kitStore.put(_dockFinderStyleStoreKey, enabled);
}

/// Whether emptying the Trash from the Dock asks for confirmation first
/// (matching macOS Finder's default safety dialog).
final ValueNotifier<bool> kitDockConfirmEmptyTrash = ValueNotifier<bool>(
  kitStore.read()[_dockConfirmEmptyTrashStoreKey] != false,
);

void setKitDockConfirmEmptyTrash(bool enabled) {
  if (kitDockConfirmEmptyTrash.value == enabled) return;
  kitDockConfirmEmptyTrash.value = enabled;
  kitStore.put(_dockConfirmEmptyTrashStoreKey, enabled);
}

/// Returns whether [appId] identifies a standard Linux desktop file manager
/// eligible for optional macOS Finder styling.
bool isDockFileManagerAppId(String appId) {
  final lower = appId.trim().toLowerCase();
  if (lower.isEmpty) return false;
  return lower == 'files' ||
      lower == 'nautilus' ||
      lower == 'org.gnome.nautilus' ||
      lower == 'dolphin' ||
      lower == 'org.kde.dolphin' ||
      lower == 'thunar' ||
      lower == 'nemo' ||
      lower == 'pcmanfm' ||
      lower == 'pcmanfm-qt' ||
      lower == 'caja' ||
      lower.endsWith('.nautilus') ||
      lower.endsWith('.dolphin');
}

/// Classic macOS Sequoia/Tahoe blue-and-white Finder smiling icon painted as a
/// crisp vector tile.
class DockFinderIcon extends StatelessWidget {
  const DockFinderIcon({
    required this.size,
    this.pressed = false,
    super.key,
  });

  final double size;
  final bool pressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _FinderIconPainter(pressed: pressed)),
    );
  }
}

class _FinderIconPainter extends CustomPainter {
  const _FinderIconPainter({required this.pressed});

  final bool pressed;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final r = w * 0.225;
    final tile = RRect.fromLTRBR(0, 0, w, h, Radius.circular(r));

    canvas.save();
    canvas.clipRRect(tile);

    // Right light/silver-white half
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, h),
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(0, 0),
          Offset(0, h),
          const <Color>[Color(0xFFF6F9FF), Color(0xFFDDE7F6)],
        ),
    );

    // Left iconic Finder blue half with gentle S-curve nose divider
    final bluePath = Path()
      ..moveTo(0, 0)
      ..lineTo(w * 0.56, 0)
      ..quadraticBezierTo(w * 0.44, h * 0.34, w * 0.43, h * 0.54)
      ..lineTo(w * 0.54, h * 0.56)
      ..quadraticBezierTo(w * 0.47, h * 0.78, w * 0.54, h)
      ..lineTo(0, h)
      ..close();

    canvas.drawPath(
      bluePath,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, 0),
          Offset(w * 0.6, h),
          const <Color>[Color(0xFF42B8FF), Color(0xFF1477F2)],
        ),
    );

    // Subtle ridge shadow along the split nose line
    final noseShadow = Path()
      ..moveTo(w * 0.56, 0)
      ..quadraticBezierTo(w * 0.44, h * 0.34, w * 0.43, h * 0.54)
      ..lineTo(w * 0.54, h * 0.56)
      ..quadraticBezierTo(w * 0.47, h * 0.78, w * 0.54, h);
    canvas.drawPath(
      noseShadow,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = (w * 0.024).clamp(1.0, 2.2)
        ..color = const Color(0x280B3B8C),
    );

    // Eyes
    final eyePaint = Paint()
      ..color = const Color(0xFF1C2330)
      ..strokeCap = StrokeCap.round
      ..strokeWidth = (w * 0.062).clamp(2.2, 5.2);
    canvas.drawLine(
      Offset(w * 0.275, h * 0.27),
      Offset(w * 0.275, h * 0.39),
      eyePaint,
    );
    canvas.drawLine(
      Offset(w * 0.725, h * 0.27),
      Offset(w * 0.725, h * 0.39),
      eyePaint,
    );

    // Smile curve
    final smilePath = Path()
      ..moveTo(w * 0.21, h * 0.65)
      ..quadraticBezierTo(w * 0.50, h * 0.85, w * 0.79, h * 0.65);
    canvas.drawPath(
      smilePath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = (w * 0.056).clamp(2.0, 4.6)
        ..color = const Color(0xFF1C2330),
    );

    // Subtle glossy top highlight & pressed dim
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, h * 0.42),
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(0, 0),
          Offset(0, h * 0.42),
          const <Color>[Color(0x28FFFFFF), Color(0x00FFFFFF)],
        ),
    );
    if (pressed) {
      canvas.drawRect(
        Rect.fromLTWH(0, 0, w, h),
        Paint()..color = const Color(0x36000000),
      );
    }

    canvas.restore();

    // Crisp outer rim
    canvas.drawRRect(
      tile.deflate(0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = const Color(0x22000000),
    );
  }

  @override
  bool shouldRepaint(_FinderIconPainter old) => old.pressed != pressed;
}
