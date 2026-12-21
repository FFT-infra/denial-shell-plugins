import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'detached_run.dart';
import 'wayland_display.dart';

int _sampleNonce = 0;

/// Parses a binary P6 PPM buffer and returns the outlier-resistant median
/// luminance color across evenly spaced samples on the middle rows, formatted
/// as opaque `0xFFRRGGBB`.
///
/// Returns `null` if the buffer is malformed or empty.
int? parseMedianPpmStripColorArgb(Uint8List bytes, {int sampleCount = 9}) {
  if (bytes.length < 12) return null;
  var idx = 0;

  String? nextToken() {
    while (idx < bytes.length) {
      final b = bytes[idx];
      if (b == 0x20 || b == 0x09 || b == 0x0A || b == 0x0D) {
        idx++;
        continue;
      }
      if (b == 0x23) {
        // Skip PPM `# ... \n` comment line.
        while (idx < bytes.length && bytes[idx] != 0x0A) {
          idx++;
        }
        continue;
      }
      break;
    }
    if (idx >= bytes.length) return null;
    final start = idx;
    while (idx < bytes.length) {
      final b = bytes[idx];
      if (b == 0x20 || b == 0x09 || b == 0x0A || b == 0x0D) break;
      idx++;
    }
    return String.fromCharCodes(bytes, start, idx);
  }

  final magic = nextToken();
  if (magic != 'P6') return null;
  final w = int.tryParse(nextToken() ?? '');
  final h = int.tryParse(nextToken() ?? '');
  final maxVal = int.tryParse(nextToken() ?? '');
  if (w == null || h == null || maxVal == null || w <= 0 || h <= 0 || maxVal != 255) {
    return null;
  }
  // Exactly one whitespace byte separates maxVal from binary pixel payload.
  if (idx >= bytes.length) return null;
  idx++;
  final pixelStart = idx;
  final expectedBytes = w * h * 3;
  if (pixelStart + expectedBytes > bytes.length) return null;

  final count = sampleCount.clamp(1, w);
  final row = math.min(h - 1, h ~/ 2);
  final samples = <({int argb, double lum})>[];
  for (var i = 0; i < count; i++) {
    final x = ((i + 0.5) * w / count).floor().clamp(0, w - 1);
    final off = pixelStart + (row * w + x) * 3;
    final r = bytes[off];
    final g = bytes[off + 1];
    final b = bytes[off + 2];
    final lum = 0.2126 * r + 0.7152 * g + 0.0722 * b;
    samples.add((argb: 0xFF000000 | (r << 16) | (g << 8) | b, lum: lum));
  }
  samples.sort((a, b) => a.lum.compareTo(b.lum));
  return samples[samples.length ~/ 2].argb;
}

/// Captures a tiny 4px horizontal strip inside a running Wayland window via
/// `grim -t ppm` into tmpfs (`XDG_RUNTIME_DIR`) and returns the median color
/// as `0xFFRRGGBB`, or `null` if `grim` is unavailable or capture fails.
///
/// Designed for one-shot async invocation on window focus (zero continuous
/// polling overhead, ~15ms on RAM tmpfs).
Future<int?> sampleWaylandRegionMedianArgb({
  required int x,
  required int y,
  required int width,
  required int height,
}) async {
  if (width < 8 || height < 2) return null;
  final runtimeDir = Platform.environment['XDG_RUNTIME_DIR'];
  final dir = (runtimeDir != null && runtimeDir.startsWith('/'))
      ? runtimeDir
      : Directory.systemTemp.path;
  final tmpPath =
      '$dir/.denial-edge-sample-$pid-${++_sampleNonce}.ppm';
  final file = File(tmpPath);
  try {
    final res = await runDetached(
      'grim',
      <String>['-g', '$x,$y ${width}x$height', '-t', 'ppm', tmpPath],
      environment: WaylandDisplay.openerEnvironment(),
      timeout: const Duration(milliseconds: 900),
    );
    if (res.exitCode != 0 || !file.existsSync()) return null;
    final bytes = await file.readAsBytes();
    return parseMedianPpmStripColorArgb(bytes);
  } catch (_) {
    return null;
  } finally {
    try {
      if (file.existsSync()) file.deleteSync();
    } catch (_) {}
  }
}
