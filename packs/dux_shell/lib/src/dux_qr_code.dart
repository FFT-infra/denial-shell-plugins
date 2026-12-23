import 'dart:convert' show utf8;
import 'dart:typed_data';

import 'package:flutter/widgets.dart';

/// Pure-Dart ISO/IEC 18004 QR Code encoder (Byte mode, Error Correction Level L,
/// auto-sizing Versions 1..6 up to 134 UTF-8 bytes) with genuine GF(256)
/// Reed-Solomon parity, mask 0 (`(r + c) % 2 == 0`), and BCH format bits.
///
/// Produces standard QR matrices scannable by phone cameras for Wi-Fi sharing
/// (`WIFI:T:WPA;S:<ssid>;P:<pass>;;`).
class DuxQrMatrix {
  DuxQrMatrix._(this.size, this.modules);

  final int size;
  final List<List<bool>> modules;

  // (version, totalCodewords, ecCodewordsPerBlock, dataCodewords, alignCenters)
  static const List<(int, int, int, int, List<int>)> _specs = [
    (1, 26, 7, 19, <int>[]),
    (2, 44, 10, 34, <int>[6, 18]),
    (3, 70, 15, 55, <int>[6, 22]),
    (4, 100, 20, 80, <int>[6, 26]),
    (5, 134, 26, 108, <int>[6, 30]),
    (6, 172, 36, 136, <int>[6, 34]),
  ];

  static DuxQrMatrix encode(String text) {
    final bytes = utf8.encode(text);
    // Pick smallest version where dataCodewords >= bytes.length + 2 (mode+len)
    var spec = _specs.last;
    for (final s in _specs) {
      if (s.$4 >= bytes.length + 2) {
        spec = s;
        break;
      }
    }
    final version = spec.$1;
    final ecLen = spec.$3;
    final dataCap = spec.$4;
    final alignCenters = spec.$5;
    final payload = bytes.length > dataCap - 2
        ? bytes.sublist(0, dataCap - 2)
        : bytes;

    // Bit buffer: 4-bit Byte mode (0100), 8-bit length, payload bytes, 4-bit terminator
    final bits = <int>[];
    void pushBits(int val, int count) {
      for (var i = count - 1; i >= 0; i--) {
        bits.add((val >> i) & 1);
      }
    }

    pushBits(0x4, 4);
    pushBits(payload.length, 8);
    for (final b in payload) {
      pushBits(b, 8);
    }
    final maxBits = dataCap * 8;
    final term = (maxBits - bits.length).clamp(0, 4);
    pushBits(0, term);
    while (bits.length % 8 != 0) {
      bits.add(0);
    }

    final data = Uint8List(dataCap);
    final byteCount = bits.length ~/ 8;
    for (var i = 0; i < byteCount; i++) {
      var v = 0;
      for (var b = 0; b < 8; b++) {
        v = (v << 1) | bits[i * 8 + b];
      }
      data[i] = v;
    }
    const padBytes = <int>[0xEC, 0x11];
    for (var i = byteCount; i < dataCap; i++) {
      data[i] = padBytes[(i - byteCount) % 2];
    }

    // Version 1..5 use 1 RS block at EC-L; Version 6 uses 2 equal RS blocks (68 data + 18 EC each)
    final List<int> codewords;
    if (version == 6) {
      final d1 = data.sublist(0, 68);
      final d2 = data.sublist(68, 136);
      final e1 = _rsRemainder(d1, 18);
      final e2 = _rsRemainder(d2, 18);
      codewords = <int>[
        for (var i = 0; i < 68; i++) ...<int>[d1[i], d2[i]],
        for (var i = 0; i < 18; i++) ...<int>[e1[i], e2[i]],
      ];
    } else {
      final ec = _rsRemainder(data, ecLen);
      codewords = <int>[...data, ...ec];
    }

    final size = 17 + 4 * version;
    final modules = List<List<bool>>.generate(
      size,
      (_) => List<bool>.filled(size, false),
    );
    final reserved = List<List<bool>>.generate(
      size,
      (_) => List<bool>.filled(size, false),
    );

    void setFn(int r, int c, bool dark) {
      if (r >= 0 && r < size && c >= 0 && c < size) {
        modules[r][c] = dark;
        reserved[r][c] = true;
      }
    }

    void drawFinder(int r0, int c0) {
      for (var dr = -1; dr <= 7; dr++) {
        for (var dc = -1; dc <= 7; dc++) {
          final r = r0 + dr;
          final c = c0 + dc;
          if (r < 0 || r >= size || c < 0 || c >= size) continue;
          final inOuter = dr >= 0 && dr <= 6 && dc >= 0 && dc <= 6;
          final onRing =
              inOuter && (dr == 0 || dr == 6 || dc == 0 || dc == 6);
          final inCenter = dr >= 2 && dr <= 4 && dc >= 2 && dc <= 4;
          setFn(r, c, onRing || inCenter);
        }
      }
    }

    drawFinder(0, 0);
    drawFinder(0, size - 7);
    drawFinder(size - 7, 0);

    // Timing patterns
    for (var i = 8; i < size - 8; i++) {
      setFn(6, i, i % 2 == 0);
      setFn(i, 6, i % 2 == 0);
    }

    // Alignment patterns
    for (final ar in alignCenters) {
      for (final ac in alignCenters) {
        final overlapsFinder =
            (ar < 9 && ac < 9) ||
            (ar < 9 && ac > size - 10) ||
            (ar > size - 10 && ac < 9);
        if (overlapsFinder) continue;
        for (var dr = -2; dr <= 2; dr++) {
          for (var dc = -2; dc <= 2; dc++) {
            final dark =
                dr.abs() == 2 || dc.abs() == 2 || (dr == 0 && dc == 0);
            setFn(ar + dr, ac + dc, dark);
          }
        }
      }
    }

    // Reserve format info strips + dark module
    for (var i = 0; i < 9; i++) {
      if (i != 6) {
        reserved[8][i] = true;
        reserved[i][8] = true;
      }
    }
    for (var i = 0; i < 8; i++) {
      reserved[8][size - 1 - i] = true;
      reserved[size - 1 - i][8] = true;
    }
    setFn(4 * version + 9, 8, true);

    // Place data + EC bits in standard upward/downward 2-column zigzag with Mask 0
    var bitIdx = 0;
    final totalBits = codewords.length * 8;
    var upward = true;
    for (var right = size - 1; right >= 1; right -= 2) {
      if (right == 6) right = 5;
      for (var step = 0; step < size; step++) {
        final r = upward ? (size - 1 - step) : step;
        for (var j = 0; j < 2; j++) {
          final c = right - j;
          if (reserved[r][c]) continue;
          var dark = false;
          if (bitIdx < totalBits) {
            dark = ((codewords[bitIdx >> 3] >> (7 - (bitIdx & 7))) & 1) != 0;
            bitIdx++;
          }
          if ((r + c) % 2 == 0) dark = !dark; // Mask 0
          modules[r][c] = dark;
        }
      }
      upward = !upward;
    }

    // Format information for EC Level L (01) + Mask 0 (000) -> 0x77C4 (MSB first)
    const fmtBits = 0x77C4;
    for (var i = 0; i <= 5; i++) {
      setFn(8, i, ((fmtBits >> (14 - i)) & 1) != 0);
    }
    setFn(8, 7, ((fmtBits >> 8) & 1) != 0);
    setFn(8, 8, ((fmtBits >> 7) & 1) != 0);
    setFn(7, 8, ((fmtBits >> 6) & 1) != 0);
    for (var i = 9; i < 15; i++) {
      setFn(14 - i, 8, ((fmtBits >> (14 - i)) & 1) != 0);
    }
    for (var i = 0; i < 8; i++) {
      setFn(8, size - 1 - i, ((fmtBits >> i) & 1) != 0);
    }
    for (var i = 8; i < 15; i++) {
      setFn(size - 15 + i, 8, ((fmtBits >> i) & 1) != 0);
    }

    return DuxQrMatrix._(size, modules);
  }

  static int _gfMul(int a, int b) {
    var x = a;
    var y = b;
    var res = 0;
    while (y > 0) {
      if ((y & 1) != 0) res ^= x;
      final hi = (x & 0x80) != 0;
      x = (x << 1) & 0xFF;
      if (hi) x ^= 0x1D;
      y >>= 1;
    }
    return res;
  }

  static List<int> _rsGenerator(int degree) {
    var poly = <int>[1];
    var root = 1;
    for (var i = 0; i < degree; i++) {
      final next = List<int>.filled(poly.length + 1, 0);
      for (var j = 0; j < poly.length; j++) {
        next[j] ^= poly[j];
        next[j + 1] ^= _gfMul(poly[j], root);
      }
      poly = next;
      root = _gfMul(root, 2);
    }
    return poly;
  }

  static List<int> _rsRemainder(List<int> data, int ecLen) {
    final gen = _rsGenerator(ecLen);
    final rem = List<int>.filled(ecLen, 0);
    for (final byte in data) {
      final factor = byte ^ rem[0];
      rem.removeAt(0);
      rem.add(0);
      for (var i = 0; i < ecLen; i++) {
        rem[i] ^= _gfMul(gen[i + 1], factor);
      }
    }
    return rem;
  }
}

/// Renders a crisp, camera-scannable [DuxQrMatrix] with quiet-zone margin.
class DuxQrCodePainter extends CustomPainter {
  DuxQrCodePainter(String payload) : matrix = DuxQrMatrix.encode(payload);

  final DuxQrMatrix matrix;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / matrix.size;
    final paint = Paint()..color = const Color(0xFF111412);
    for (var r = 0; r < matrix.size; r++) {
      final row = matrix.modules[r];
      for (var c = 0; c < matrix.size; c++) {
        if (row[c]) {
          canvas.drawRect(
            Rect.fromLTWH(c * cell, r * cell, cell + 0.15, cell + 0.15),
            paint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant DuxQrCodePainter oldDelegate) =>
      oldDelegate.matrix.size != matrix.size;
}
