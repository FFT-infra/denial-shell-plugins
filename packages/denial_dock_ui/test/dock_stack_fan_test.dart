import 'dart:io';
import 'dart:math' as math;

import 'package:denial_dock_ui/src/dock_stack_fan.dart';

void main() {
  // Rows rise from the anchor and drift to the right on a power curve, so the
  // gap between neighbours grows with the slot.
  final rows = DockStackFan.layout(
    widths: const [200, 200, 200, 200],
    anchorX: 500,
    bottom: 1000,
  );
  _expect(rows.length == 4, 'one row per width');
  _expect(rows[0].bottom < 1000, 'the first row sits above the anchor');
  for (var i = 1; i < rows.length; i++) {
    _expect(rows[i].top < rows[i - 1].top, 'row $i rises above row ${i - 1}');
    _expect(rows[i].right > rows[i - 1].right, 'row $i drifts right');
  }
  final firstGap = rows[1].right - rows[0].right;
  final lastGap = rows[3].right - rows[2].right;
  _expect(lastGap > firstGap, 'the drift widens with the slot');

  // Every row's card sits on the right edge, so the card column traces the
  // arc, and the column starts straight above the anchor.
  for (final row in rows) {
    _expect(
      (row.iconX - (row.right - DockStackFan.thumbSize / 2)).abs() < 0.01,
      'row ${row.index} right-aligns its card',
    );
  }
  _expect(rows[0].iconX == 500, 'the first card is centred on the anchor');

  // A macOS stack turns its rows linearly along the arc, starting at
  // baseTiltDegrees (~1.5 deg) on row 0 and stepping by tiltDegrees (~1.2 deg).
  _expect(
    (rows[0].angle.abs() -
                DockStackFan.baseTiltDegrees * math.pi / 180)
            .abs() <
        1e-9,
    'row 0 starts with macOS base tilt',
  );
  _expect(
    (rows[1].angle.abs() -
                DockStackFan.rowTiltDegrees(1) * math.pi / 180)
            .abs() <
        1e-9,
    'the second row tilts one step further',
  );
  _expect(rows[3].angle > rows[1].angle, 'a right lean lifts progressively');

  // The rows never overlap vertically, whatever the label widths.
  for (var i = 1; i < rows.length; i++) {
    _expect(
      rows[i].bottom <= rows[i - 1].top + 0.01,
      'row $i clears row ${i - 1}',
    );
  }

  // A hit inside a row counts; the space beside it does not.
  _expect(
    DockStackFan.hitTest(rows, rows[2].centerX, rows[2].centerY) == 2,
    'the centre of a row hits that row',
  );
  _expect(
    DockStackFan.hitTest(rows, -5000, -5000) == null,
    'a point away from the fan hits nothing',
  );
  _expect(
    DockStackFan.hitTest(rows, rows[3].centerX, rows[3].centerY) == 3,
    'the upper row wins an overlap',
  );

  // A plain rectangle test would be wrong both ways: the unrotated box's
  // corner is outside the turned row, and the turned row covers points the
  // unrotated box does not.
  final turned = rows[3];
  _expect(
    !DockStackFan.contains(turned, turned.left, turned.top),
    'the unrotated corner is outside the turned row',
  );
  // A point just inside the turned end is in the row; one just past it, on
  // the unrotated box, is not.
  const inset = 0.98;
  final cornerX =
      turned.centerX + turned.width / 2 * inset * math.cos(turned.angle);
  final cornerY =
      turned.centerY + turned.width / 2 * inset * math.sin(turned.angle);
  _expect(
    DockStackFan.contains(turned, cornerX, cornerY),
    'the turned corner is inside the row',
  );

  // A left lean mirrors the arc: the rows drift and tilt the other way, so a
  // fan near the right edge stays on the screen.
  final mirrored = DockStackFan.layout(
    widths: const [200, 200, 200],
    anchorX: 500,
    bottom: 1000,
    lean: DockFanLean.left,
  );
  _expect(
    mirrored[2].left < mirrored[0].left,
    'a left lean drifts the other way',
  );
  _expect(mirrored[2].angle < 0, 'a left lean tilts the other way');
  _expect(mirrored[0].iconX == 500, 'a left lean starts above the anchor too');
  _expect(
    (mirrored[1].left - (500 - DockStackFan.shift - DockStackFan.thumbSize / 2))
            .abs() <
        0.01,
    'the left lean keeps the card column on the anchor',
  );

  // The bounds cover the turned rows, which reach past their unrotated boxes.
  final box = DockStackFan.bounds(rows);
  _expect(box.left < rows.first.left, 'the turned labels reach further left');
  _expect(box.right >= rows.last.right, 'the bounds contain the widest row');

  // The lean follows the room: away from the nearer edge, and back when the
  // outward side has none.
  _expect(
    DockStackFan.leanFor(anchorX: 1500, left: 0, right: 1600, reach: 50) ==
        DockFanLean.right,
    'a right-of-centre anchor leans right',
  );
  _expect(
    DockStackFan.leanFor(anchorX: 1500, left: 0, right: 1600, reach: 500) ==
        DockFanLean.left,
    'no room outward leans back',
  );

  // The row count follows the screen instead of a fixed cap, on the same
  // fixed pitch a macOS stack keeps.
  final expected700 = ((700 - DockStackFan.gap) / DockStackFan.rowStep).floor();
  _expect(
    DockStackFan.fitRows(bottom: 700, top: 0) == expected700,
    'a 700 px screen fits $expected700 rows: ${DockStackFan.fitRows(bottom: 700, top: 0)}',
  );
  // Every row turns a step further, so a tall screen stops at the cap rather
  // than fanning names out past the angle they can be read at.
  _expect(
    DockStackFan.fitRows(bottom: 4000, top: 0) == DockStackFan.maxRows,
    'a tall screen stops at the cap',
  );
  _expect(
    DockStackFan.fitRows(bottom: 200, top: 0) == 2,
    'a short screen fits fewer',
  );
  _expect(
    DockStackFan.fitRows(bottom: 100, top: 100) == 1,
    'no room still leaves one row',
  );

  // A turned label lifts its far end, so a tall fan loses rows to the tilt
  // before it runs out of steps. This is the bug that clipped the top row.
  final wide = List<double>.filled(20, 260);
  final withTilt = DockStackFan.fitRows(bottom: 750, top: 0, widths: wide);
  final withoutTilt = DockStackFan.fitRows(
    bottom: 750,
    top: 0,
    widths: wide,
    tilt: 0,
  );
  _expect(
    withTilt < withoutTilt,
    'the tilt costs rows: $withTilt vs $withoutTilt',
  );
  // And the rows it keeps really do fit once turned.
  for (var i = 0; i < withTilt; i++) {
    final angle = DockStackFan.rowTiltDegrees(i) * math.pi / 180;
    final lift =
        (260 * math.sin(angle) +
            DockStackFan.rowHeight / 2 * (math.cos(angle) - 1)) *
        DockStackFan.hoverScale;
    final rise = DockStackFan.rowStep * (i + 1) + lift;
    _expect(rise <= 750 - DockStackFan.gap + 0.01, 'row $i fits: $rise');
  }

  // Each row sits one fixed pitch above the last and turns one fixed step
  // further, while the sideways drift grows with the square of the slot.
  final arc = DockStackFan.layout(
    widths: List<double>.filled(6, 180),
    anchorX: 400,
    bottom: 900,
  );
  for (var i = 0; i < arc.length; i++) {
    _expect(
      (arc[i].iconY -
                  (900 -
                      DockStackFan.rowStep * (i + 1) +
                      DockStackFan.rowHeight / 2))
              .abs() <
          1e-9,
      'row $i sits on the pitch',
    );
    _expect(
      (arc[i].iconX - (400 + DockStackFan.shift * i * i)).abs() < 1e-9,
      'row $i drifts by the square of its slot',
    );
    _expect(
      (arc[i].angle - DockStackFan.rowTiltDegrees(i) * math.pi / 180).abs() <
          1e-12,
      'row $i turns $i steps',
    );
  }
  // The drift stops at its ceiling however many rows there are.
  final tall = DockStackFan.layout(
    widths: List<double>.filled(16, 180),
    anchorX: 400,
    bottom: 2000,
  );
  _expect(
    (tall.last.iconX - (400 + DockStackFan.shiftMax)).abs() < 1e-9,
    'the drift is capped',
  );

  // The automatic view keeps the fan while every file and the row that opens
  // the folder fit, and gives way to the grid as soon as one would be left
  // out: by the screen's height, or by the cap on rows.
  _expect(
    DockStackFan.fits(files: 5, bottom: 1000, top: 0),
    'five files and the open row fit a tall screen',
  );
  _expect(
    DockStackFan.fits(
      files: DockStackFan.maxRows - 1,
      bottom: 4000,
      top: 0,
    ),
    'the cap leaves room for the open row',
  );
  _expect(
    !DockStackFan.fits(files: DockStackFan.maxRows, bottom: 4000, top: 0),
    'one file past the cap falls back to the grid',
  );
  _expect(
    !DockStackFan.fits(files: 5, bottom: 400, top: 0),
    'a short screen falls back to the grid',
  );
  _expect(
    DockStackFan.fits(files: 4, bottom: 360, top: 0) &&
        !DockStackFan.fits(
          files: 4,
          bottom: 360,
          top: 0,
          widths: List<double>.filled(5, 320),
        ),
    'wide names cost a row once they are turned',
  );
  _expect(
    DockStackFan.fits(files: 0, bottom: 100, top: 0),
    'an empty folder still gets the row that opens it',
  );

  // The keyboard walks the rows from the end the arrow points away from, and
  // stops at either end.
  _expect(
    DockStackFan.step(current: -1, count: 4, towardDock: false) == 0,
    'the first step away from the dock lands on the nearest row',
  );
  _expect(
    DockStackFan.step(current: -1, count: 4, towardDock: true) == 3,
    'the first step toward the dock lands on the far row',
  );
  _expect(
    DockStackFan.step(current: 1, count: 4, towardDock: false) == 2 &&
        DockStackFan.step(current: 1, count: 4, towardDock: true) == 0,
    'a step moves one row',
  );
  _expect(
    DockStackFan.step(current: 3, count: 4, towardDock: false) == 3 &&
        DockStackFan.step(current: 0, count: 4, towardDock: true) == 0,
    'the ends hold',
  );
  _expect(
    DockStackFan.step(current: 0, count: 0, towardDock: true) == -1,
    'no rows, no selection',
  );

  // A side dock stacks its rows vertically, centred on the icon, upright.
  final side = DockStackFan.layoutSide(
    widths: const [180, 180, 180],
    anchorY: 600,
    edgeX: 40,
    toRight: true,
  );
  _expect(side.every((row) => row.angle == 0), 'side rows stay upright');
  for (var i = 1; i < side.length; i++) {
    _expect(side[i].top > side[i - 1].top, 'side rows run downward');
    _expect(side[i].left == side[0].left, 'side rows share a column');
  }
  _expect(
    ((side[0].top + side.last.bottom) / 2 - 600).abs() < 0.01,
    'the side column is centred on the icon',
  );
  _expect(
    side[0].iconX < side[0].right,
    'a right-opening side stack puts its icon on the near edge',
  );
  final mirroredSide = DockStackFan.layoutSide(
    widths: const [180],
    anchorY: 600,
    edgeX: 1000,
    toRight: false,
  );
  _expect(
    mirroredSide.single.right <= 1000 + 0.01,
    'a left-opening side stack ends on the edge',
  );
  _expect(
    mirroredSide.single.iconX > mirroredSide.single.left,
    'a left-opening side stack keeps its icon on the near edge',
  );

  // A row is a label pill plus its own preview card, the shape a macOS stack
  // draws, so the width a fan lays out has to include both.
  _expect(
    DockStackFan.rowWidth(120) ==
        DockStackFan.pillWidth(120) +
            DockStackFan.thumbGap +
            DockStackFan.thumbSize,
    'row width is the pill plus the preview card',
  );
  _expect(
    DockStackFan.pillWidth(120) == 120 + DockStackFan.padX * 2,
    'pill width is the text plus its padding',
  );
  _expect(
    DockStackFan.maxLabelFor(availableWidth: 920) == 920 &&
        DockStackFan.maxLabelFor(availableWidth: 80) == 160,
    'dynamic label limit expands to available width with 160 floor',
  );
  _expect(
    DockStackFan.middleEllipsize('short.pdf', 20) == 'short.pdf' &&
        DockStackFan.middleEllipsize(
          'abcdefghijklmnopqrstuvwxyz0123456789.pdf',
          20,
        ).endsWith('.pdf') &&
        DockStackFan.middleEllipsize(
          'abcdefghijklmnopqrstuvwxyz0123456789.pdf',
          20,
        ).contains('…'),
    'middleEllipsize preserves extension when truncating',
  );

  // Top-dock downward Fan mirrors vertically: rows descend from top and tilt flips.
  final down = DockStackFan.layout(
    widths: const <double>[180, 180, 180],
    anchorX: 400,
    bottom: 900,
    top: 72,
    downward: true,
    lean: DockFanLean.right,
  );
  _expect(
    down.length == 3 &&
        down[0].top < down[1].top &&
        down[1].top < down[2].top &&
        down[1].angle < 0,
    'downward top-dock fan descends from top with mirrored tilt',
  );

  // Tilted rows rotate around their icon-end pivot (`pivotX, pivotY`), not
  // `centerX`: both the icon end and the swung pill tip of long upper rows
  // must stay inside `contains` and `bounds` on both leans.
  for (final lean in const [DockFanLean.left, DockFanLean.right]) {
    final tilted = DockStackFan.layout(
      widths: List<double>.filled(11, 340),
      anchorX: 700,
      bottom: 950,
      lean: lean,
    );
    final topRow = tilted.last;
    final cos = math.cos(topRow.angle);
    final sin = math.sin(topRow.angle);
    final tipDx = topRow.iconLeading ? topRow.width - 10 : -(topRow.width - 10);
    final tipX = topRow.pivotX + tipDx * cos;
    final tipY = topRow.pivotY + tipDx * sin;
    final iconDx = topRow.iconLeading
        ? DockStackFan.thumbSize / 2
        : -DockStackFan.thumbSize / 2;
    final iconHitX = topRow.pivotX + iconDx * cos;
    final iconHitY = topRow.pivotY + iconDx * sin;
    _expect(
      DockStackFan.contains(topRow, iconHitX, iconHitY) &&
          DockStackFan.contains(topRow, tipX, tipY),
      'tilted $lean row hits both icon end and swung label tip',
    );
    final box = DockStackFan.bounds(tilted);
    _expect(
      tipX >= box.left &&
          tipX <= box.right &&
          tipY >= box.top &&
          tipY <= box.bottom,
      'tilted $lean bounds enclose swung label tip',
    );
  }

  // macOS 27.0.1 calibrated Fan metrics (measured @2x Retina).
  _expect(
    DockStackFan.pillHeight == 25.5 &&
        DockStackFan.thumbSize == 58 &&
        DockStackFan.openSize == 58 &&
        DockStackFan.rowStep == 64,
    'DockStackFan metrics match macOS 27.0.1 calibration',
  );

  // Source guards: _clampFan preserves iconLeading pivot, and rotated Fan
  // capsules + open chevron squircle render analytical SDF rims outside clips.
  final layoutSrc = File('lib/src/dock_stack_layout.dart').readAsStringSync();
  final clampStart = layoutSrc.indexOf('static List<DockFanRow> _clampFan');
  final clampEnd = layoutSrc.indexOf('static double _maxLabelWidthFor');
  _expect(
    clampStart >= 0 &&
        clampEnd > clampStart &&
        layoutSrc.substring(clampStart, clampEnd).contains('iconLeading: row.iconLeading'),
    '_clampFan must preserve row.iconLeading for left-leaning fan hit-tests',
  );

  final tilesSrc = File('lib/src/dock_stack_tiles.dart').readAsStringSync();
  _expect(
    tilesSrc.contains('KitSdfSurface(') &&
        tilesSrc.contains('FilterQuality.high') &&
        tilesSrc.contains('kitGlassFrost'),
    'DockStackRowTile must use KitSdfSurface rims, FilterQuality.high, and kitGlassFrost',
  );

  final iconsSrc = File('lib/src/dock_mac_icons.dart').readAsStringSync();
  _expect(
    iconsSrc.contains('KitSdfSurface(') && iconsSrc.contains('kitGlassFrost'),
    'DockStackOpenIcon must use KitSdfSurface rims and respond to kitGlassFrost',
  );

  // Seamless open/close hand-off guards: _iconNow must apply _liftOffset, and
  // cover cards morph into DockStackIcon and cross-fade before portal unmount.
  final extrasSrc = File('lib/src/dock_extras_item.dart').readAsStringSync();
  _expect(
    extrasSrc.contains('rect.shift(_liftOffset)') &&
        extrasSrc.contains('DockStackFolderFace('),
    'DockFolderItem must shift _iconNow by _liftOffset and use DockStackFolderFace',
  );
  final viewsSrc = File('lib/src/dock_stack_views.dart').readAsStringSync();
  _expect(
    viewsSrc.contains('fanFactor: fanFactor') &&
        viewsSrc.contains('pileLayer: isCover ? index : null') &&
        viewsSrc.contains('pileOpacity > 0.001'),
    'DockStackFanRow/DockStackFolderFace must morph and cross-fade into DockStackIcon',
  );
}

void _expect(bool condition, String message) {
  if (!condition) throw StateError(message);
}
