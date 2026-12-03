import 'dart:convert';

import 'package:denial_dock_ui/src/dock_text_thumb.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('FAIL: $message');
  }
}

void main() {
  _expect(DockTextThumb.isTextExtension('md'), 'md is text');
  _expect(DockTextThumb.isTextExtension('JSON'), 'JSON is text');
  _expect(!DockTextThumb.isTextExtension('png'), 'png is not text');

  final snippet = DockTextThumb.extractSnippet(
    utf8.encode('\n  # Title\nline 2\nline 3\n'),
  );
  _expect(
    snippet != null && snippet.startsWith('  # Title\nline 2'),
    'leading blank lines trimmed and opening lines preserved',
  );

  final binary = DockTextThumb.extractSnippet(<int>[0x89, 0x50, 0x4E, 0x00, 0x47]);
  _expect(binary == null, 'binary NUL bytes rejected');
}
