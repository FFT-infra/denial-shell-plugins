import 'dart:typed_data';

import 'package:denial_services/window_edge_color_sampler.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('window_edge_color_sampler_test: $message');
  }
}

Uint8List _buildPpm(int width, int height, List<List<int>> rowColors, {String comment = ''}) {
  final header = 'P6\n${comment.isNotEmpty ? '# $comment\n' : ''}$width $height\n255\n';
  final out = BytesBuilder()..add(header.codeUnits);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final rgb = rowColors[x % rowColors.length];
      out.add(rgb);
    }
  }
  return out.toBytes();
}

void main() {
  // 1. Uniform dark navy strip parses exact #1A1B35.
  final navy = _buildPpm(9, 4, const <List<int>>[
    <int>[26, 27, 53],
  ]);
  _expect(
    parseMedianPpmStripColorArgb(navy) == 0xFF1A1B35,
    'uniform dark navy PPM resolves exact #1A1B35',
  );

  // 2. Outlier bright yellow toolbar buttons on left/right are rejected by median.
  final withButtons = _buildPpm(9, 4, const <List<int>>[
    <int>[247, 233, 168], // bright yellow button on left
    <int>[26, 27, 53],
    <int>[26, 27, 53],
    <int>[26, 27, 53],
    <int>[26, 27, 53],
    <int>[26, 27, 53],
    <int>[26, 27, 53],
    <int>[26, 27, 53],
    <int>[255, 255, 255], // bright icon on right
  ], comment: 'generated test strip');
  _expect(
    parseMedianPpmStripColorArgb(withButtons) == 0xFF1A1B35,
    'median rejects isolated bright toolbar buttons and comments',
  );

  // 3. Malformed / truncated buffers fail safely with null.
  _expect(
    parseMedianPpmStripColorArgb(Uint8List.fromList('P3\n1 1\n255\n0 0 0'.codeUnits)) == null,
    'non-P6 header returns null',
  );
  _expect(
    parseMedianPpmStripColorArgb(Uint8List.fromList('P6\n10 4\n255\n123'.codeUnits)) == null,
    'truncated payload returns null',
  );
}
