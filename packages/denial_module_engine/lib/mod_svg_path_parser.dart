/// Pure-Dart SVG path geometry & W3C elliptical arc (`A`/`a` -> cubic Bezier)
/// parser used by `mod_svg_parser.dart` and `mod_svg_painter.dart`.
library;

import 'dart:math' as math;

/// Pure-Dart 2D point.
class SvgPoint {
  const SvgPoint(this.x, this.y);
  final double x;
  final double y;
}

/// Pure-Dart 2D affine transform `[a, b, c, d, e, f]`:
/// `x' = a*x + c*y + e`, `y' = b*x + d*y + f`.
class SvgMatrix2D {
  const SvgMatrix2D(this.a, this.b, this.c, this.d, this.e, this.f);

  static const SvgMatrix2D identity = SvgMatrix2D(1, 0, 0, 1, 0, 0);

  final double a;
  final double b;
  final double c;
  final double d;
  final double e;
  final double f;

  bool get isIdentity =>
      a == 1 && b == 0 && c == 0 && d == 1 && e == 0 && f == 0;

  SvgMatrix2D multiply(SvgMatrix2D o) => SvgMatrix2D(
    a * o.a + c * o.b,
    b * o.a + d * o.b,
    a * o.c + c * o.d,
    b * o.c + d * o.d,
    a * o.e + c * o.f + e,
    b * o.e + d * o.f + f,
  );

  SvgPoint transformPoint(double x, double y) =>
      SvgPoint(a * x + c * y + e, b * x + d * y + f);

  static SvgMatrix2D translate(double tx, double ty) =>
      SvgMatrix2D(1, 0, 0, 1, tx, ty);

  static SvgMatrix2D scale(double sx, double sy) =>
      SvgMatrix2D(sx, 0, 0, sy, 0, 0);

  static SvgMatrix2D rotate(double deg, [double cx = 0, double cy = 0]) {
    final rad = deg * math.pi / 180.0;
    final cosA = math.cos(rad);
    final sinA = math.sin(rad);
    final rot = SvgMatrix2D(cosA, sinA, -sinA, cosA, 0, 0);
    if (cx == 0 && cy == 0) return rot;
    return translate(cx, cy).multiply(rot).multiply(translate(-cx, -cy));
  }
}

/// Pure-Dart path drawing operation emitted by [parseSvgPathOps].
enum SvgPathOpKind { moveTo, lineTo, cubicTo, quadTo, close }

class SvgPathOp {
  const SvgPathOp(this.kind, [this.args = const <double>[]]);
  final SvgPathOpKind kind;
  final List<double> args;

  SvgPathOp transform(SvgMatrix2D m) {
    if (m.isIdentity || kind == SvgPathOpKind.close) return this;
    final out = <double>[];
    for (var i = 0; i + 1 < args.length; i += 2) {
      final pt = m.transformPoint(args[i], args[i + 1]);
      out.add(pt.x);
      out.add(pt.y);
    }
    return SvgPathOp(kind, out);
  }
}

/// Converts a W3C SVG elliptical arc segment from `(x1, y1)` to `(x2, y2)`
/// into zero or more cubic Bezier [SvgPathOp]s (SVG 1.1 Appendix F.6.5/F.6.6).
List<SvgPathOp> svgArcToCubicBeziers({
  required double x1,
  required double y1,
  required double rx,
  required double ry,
  required double xAxisRotationDeg,
  required bool largeArcFlag,
  required bool sweepFlag,
  required double x2,
  required double y2,
}) {
  if ((x1 - x2).abs() < 1e-9 && (y1 - y2).abs() < 1e-9) {
    return const <SvgPathOp>[];
  }
  var arx = rx.abs();
  var ary = ry.abs();
  if (arx < 1e-9 || ary < 1e-9) {
    return <SvgPathOp>[
      SvgPathOp(SvgPathOpKind.lineTo, <double>[x2, y2]),
    ];
  }

  final phi = (xAxisRotationDeg % 360.0) * math.pi / 180.0;
  final cosPhi = math.cos(phi);
  final sinPhi = math.sin(phi);

  final dx2 = (x1 - x2) / 2.0;
  final dy2 = (y1 - y2) / 2.0;
  final x1p = cosPhi * dx2 + sinPhi * dy2;
  final y1p = -sinPhi * dx2 + cosPhi * dy2;

  var rxSq = arx * arx;
  var rySq = ary * ary;
  final x1pSq = x1p * x1p;
  final y1pSq = y1p * y1p;

  final lambda = x1pSq / rxSq + y1pSq / rySq;
  if (lambda > 1.0) {
    final root = math.sqrt(lambda);
    arx *= root;
    ary *= root;
    rxSq = arx * arx;
    rySq = ary * ary;
  }

  final sign = largeArcFlag == sweepFlag ? -1.0 : 1.0;
  final num = math.max(0.0, rxSq * rySq - rxSq * y1pSq - rySq * x1pSq);
  final denom = rxSq * y1pSq + rySq * x1pSq;
  final coef = denom > 1e-12 ? sign * math.sqrt(num / denom) : 0.0;
  final cxp = coef * (arx * y1p / ary);
  final cyp = coef * -(ary * x1p / arx);

  final cx = cosPhi * cxp - sinPhi * cyp + (x1 + x2) / 2.0;
  final cy = sinPhi * cxp + cosPhi * cyp + (y1 + y2) / 2.0;

  double vecAngle(double ux, double uy, double vx, double vy) {
    final dot = ux * vx + uy * vy;
    final len = math.sqrt((ux * ux + uy * uy) * (vx * vx + vy * vy));
    if (len < 1e-12) return 0.0;
    final ratio = (dot / len).clamp(-1.0, 1.0);
    final ang = math.acos(ratio);
    return (ux * vy - uy * vx) < 0 ? -ang : ang;
  }

  final ux = (x1p - cxp) / arx;
  final uy = (y1p - cyp) / ary;
  final vx = (-x1p - cxp) / arx;
  final vy = (-y1p - cyp) / ary;

  final theta1 = vecAngle(1.0, 0.0, ux, uy);
  var dTheta = vecAngle(ux, uy, vx, vy);
  if (!sweepFlag && dTheta > 0) {
    dTheta -= 2.0 * math.pi;
  } else if (sweepFlag && dTheta < 0) {
    dTheta += 2.0 * math.pi;
  }

  final segCount = math.max(1, (dTheta.abs() / (math.pi / 2.0)).ceil());
  final delta = dTheta / segCount;
  final t = (4.0 / 3.0) * math.tan(delta / 4.0);

  final out = <SvgPathOp>[];
  var curAngle = theta1;
  for (var i = 0; i < segCount; i++) {
    final nextAngle = curAngle + delta;
    final cos1 = math.cos(curAngle);
    final sin1 = math.sin(curAngle);
    final cos2 = math.cos(nextAngle);
    final sin2 = math.sin(nextAngle);

    final e1x = arx * (cos1 - t * sin1);
    final e1y = ary * (sin1 + t * cos1);
    final e2x = arx * (cos2 + t * sin2);
    final e2y = ary * (sin2 - t * cos2);
    final ex = arx * cos2;
    final ey = ary * sin2;

    final c1x = cosPhi * e1x - sinPhi * e1y + cx;
    final c1y = sinPhi * e1x + cosPhi * e1y + cy;
    final c2x = cosPhi * e2x - sinPhi * e2y + cx;
    final c2y = sinPhi * e2x + cosPhi * e2y + cy;
    final endX = i == segCount - 1 ? x2 : (cosPhi * ex - sinPhi * ey + cx);
    final endY = i == segCount - 1 ? y2 : (sinPhi * ex + cosPhi * ey + cy);

    out.add(
      SvgPathOp(SvgPathOpKind.cubicTo, <double>[c1x, c1y, c2x, c2y, endX, endY]),
    );
    curAngle = nextAngle;
  }
  return out;
}

/// Parses SVG `<path d="...">` commands (`M/L/H/V/C/S/Q/T/A/Z`, absolute &
/// relative, including compressed arc flag notation like `a1 1 0 012 3`).
List<SvgPathOp> parseSvgPathOps(String d) {
  final ops = <SvgPathOp>[];
  final n = d.length;
  var pos = 0;

  void skipSep() {
    while (pos < n) {
      final c = d.codeUnitAt(pos);
      if (c == 0x20 || c == 0x09 || c == 0x0a || c == 0x0d || c == 0x2c) {
        pos++;
      } else {
        break;
      }
    }
  }

  bool isLetter(int c) => (c >= 65 && c <= 90) || (c >= 97 && c <= 122);

  double? readNumber() {
    skipSep();
    if (pos >= n) return null;
    final start = pos;
    final c0 = d.codeUnitAt(pos);
    if (c0 == 0x2b || c0 == 0x2d) pos++;
    var hasDigits = false;
    while (pos < n && d.codeUnitAt(pos) >= 0x30 && d.codeUnitAt(pos) <= 0x39) {
      hasDigits = true;
      pos++;
    }
    if (pos < n && d.codeUnitAt(pos) == 0x2e) {
      pos++;
      while (pos < n && d.codeUnitAt(pos) >= 0x30 && d.codeUnitAt(pos) <= 0x39) {
        hasDigits = true;
        pos++;
      }
    }
    if (!hasDigits) {
      pos = start;
      return null;
    }
    if (pos < n && (d.codeUnitAt(pos) == 0x65 || d.codeUnitAt(pos) == 0x45)) {
      final expStart = pos;
      pos++;
      if (pos < n && (d.codeUnitAt(pos) == 0x2b || d.codeUnitAt(pos) == 0x2d)) {
        pos++;
      }
      var expDigits = false;
      while (pos < n && d.codeUnitAt(pos) >= 0x30 && d.codeUnitAt(pos) <= 0x39) {
        expDigits = true;
        pos++;
      }
      if (!expDigits) pos = expStart;
    }
    return double.tryParse(d.substring(start, pos));
  }

  bool? readArcFlag() {
    skipSep();
    if (pos >= n) return null;
    final c = d.codeUnitAt(pos);
    if (c == 0x30) {
      pos++;
      return false;
    }
    if (c == 0x31) {
      pos++;
      return true;
    }
    return null;
  }

  var cmd = '';
  var curX = 0.0;
  var curY = 0.0;
  var startX = 0.0;
  var startY = 0.0;
  var lastCx = 0.0;
  var lastCy = 0.0;
  var lastCmd = '';

  while (true) {
    skipSep();
    if (pos >= n) break;
    if (isLetter(d.codeUnitAt(pos))) {
      cmd = d[pos++];
      if (cmd == 'Z' || cmd == 'z') {
        ops.add(const SvgPathOp(SvgPathOpKind.close));
        curX = startX;
        curY = startY;
        lastCmd = cmd;
        continue;
      }
    } else if (cmd == 'M') {
      cmd = 'L';
    } else if (cmd == 'm') {
      cmd = 'l';
    } else if (cmd.isEmpty) {
      break;
    }

    final beforePos = pos;
    switch (cmd) {
      case 'M':
      case 'm':
        final x = readNumber();
        final y = readNumber();
        if (x == null || y == null) break;
        curX = (cmd == 'm' ? curX : 0.0) + x;
        curY = (cmd == 'm' ? curY : 0.0) + y;
        startX = curX;
        startY = curY;
        ops.add(SvgPathOp(SvgPathOpKind.moveTo, <double>[curX, curY]));
      case 'L':
      case 'l':
        final x = readNumber();
        final y = readNumber();
        if (x == null || y == null) break;
        curX = (cmd == 'l' ? curX : 0.0) + x;
        curY = (cmd == 'l' ? curY : 0.0) + y;
        ops.add(SvgPathOp(SvgPathOpKind.lineTo, <double>[curX, curY]));
      case 'H':
      case 'h':
        final x = readNumber();
        if (x == null) break;
        curX = (cmd == 'h' ? curX : 0.0) + x;
        ops.add(SvgPathOp(SvgPathOpKind.lineTo, <double>[curX, curY]));
      case 'V':
      case 'v':
        final y = readNumber();
        if (y == null) break;
        curY = (cmd == 'v' ? curY : 0.0) + y;
        ops.add(SvgPathOp(SvgPathOpKind.lineTo, <double>[curX, curY]));
      case 'C':
      case 'c':
        final rel = cmd == 'c';
        final x1 = readNumber();
        final y1 = readNumber();
        final x2 = readNumber();
        final y2 = readNumber();
        final x = readNumber();
        final y = readNumber();
        if (x1 == null || y1 == null || x2 == null || y2 == null || x == null || y == null) {
          break;
        }
        final ax1 = (rel ? curX : 0.0) + x1;
        final ay1 = (rel ? curY : 0.0) + y1;
        final ax2 = (rel ? curX : 0.0) + x2;
        final ay2 = (rel ? curY : 0.0) + y2;
        final ax = (rel ? curX : 0.0) + x;
        final ay = (rel ? curY : 0.0) + y;
        ops.add(SvgPathOp(SvgPathOpKind.cubicTo, <double>[ax1, ay1, ax2, ay2, ax, ay]));
        lastCx = ax2;
        lastCy = ay2;
        curX = ax;
        curY = ay;
      case 'S':
      case 's':
        final rel = cmd == 's';
        final c1x =
            (lastCmd == 'C' || lastCmd == 'c' || lastCmd == 'S' || lastCmd == 's')
            ? 2 * curX - lastCx
            : curX;
        final c1y =
            (lastCmd == 'C' || lastCmd == 'c' || lastCmd == 'S' || lastCmd == 's')
            ? 2 * curY - lastCy
            : curY;
        final x2 = readNumber();
        final y2 = readNumber();
        final x = readNumber();
        final y = readNumber();
        if (x2 == null || y2 == null || x == null || y == null) break;
        final ax2 = (rel ? curX : 0.0) + x2;
        final ay2 = (rel ? curY : 0.0) + y2;
        final ax = (rel ? curX : 0.0) + x;
        final ay = (rel ? curY : 0.0) + y;
        ops.add(SvgPathOp(SvgPathOpKind.cubicTo, <double>[c1x, c1y, ax2, ay2, ax, ay]));
        lastCx = ax2;
        lastCy = ay2;
        curX = ax;
        curY = ay;
      case 'Q':
      case 'q':
        final rel = cmd == 'q';
        final cx = readNumber();
        final cy = readNumber();
        final x = readNumber();
        final y = readNumber();
        if (cx == null || cy == null || x == null || y == null) break;
        final acx = (rel ? curX : 0.0) + cx;
        final acy = (rel ? curY : 0.0) + cy;
        final ax = (rel ? curX : 0.0) + x;
        final ay = (rel ? curY : 0.0) + y;
        ops.add(SvgPathOp(SvgPathOpKind.quadTo, <double>[acx, acy, ax, ay]));
        lastCx = acx;
        lastCy = acy;
        curX = ax;
        curY = ay;
      case 'T':
      case 't':
        final rel = cmd == 't';
        final cx =
            (lastCmd == 'Q' || lastCmd == 'q' || lastCmd == 'T' || lastCmd == 't')
            ? 2 * curX - lastCx
            : curX;
        final cy =
            (lastCmd == 'Q' || lastCmd == 'q' || lastCmd == 'T' || lastCmd == 't')
            ? 2 * curY - lastCy
            : curY;
        final x = readNumber();
        final y = readNumber();
        if (x == null || y == null) break;
        final ax = (rel ? curX : 0.0) + x;
        final ay = (rel ? curY : 0.0) + y;
        ops.add(SvgPathOp(SvgPathOpKind.quadTo, <double>[cx, cy, ax, ay]));
        lastCx = cx;
        lastCy = cy;
        curX = ax;
        curY = ay;
      case 'A':
      case 'a':
        final rel = cmd == 'a';
        final rx = readNumber();
        final ry = readNumber();
        final rot = readNumber();
        final largeArc = readArcFlag();
        final sweep = readArcFlag();
        final x = readNumber();
        final y = readNumber();
        if (rx == null ||
            ry == null ||
            rot == null ||
            largeArc == null ||
            sweep == null ||
            x == null ||
            y == null) {
          break;
        }
        final ax = (rel ? curX : 0.0) + x;
        final ay = (rel ? curY : 0.0) + y;
        ops.addAll(
          svgArcToCubicBeziers(
            x1: curX,
            y1: curY,
            rx: rx,
            ry: ry,
            xAxisRotationDeg: rot,
            largeArcFlag: largeArc,
            sweepFlag: sweep,
            x2: ax,
            y2: ay,
          ),
        );
        curX = ax;
        curY = ay;
      default:
        readNumber();
    }
    lastCmd = cmd;
    if (pos == beforePos) pos++;
  }
  return ops;
}
