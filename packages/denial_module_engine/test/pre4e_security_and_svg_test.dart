import 'package:denial_module_engine/mod_svg_parser.dart';

void _expect(bool condition, String message) {
  if (!condition) {
    throw StateError('pre4e_security_and_svg_test failed: $message');
  }
}

void main() {
  // SVG parser skips <defs>, <clipPath>, <mask>, <symbol> subtrees.
  const svgXml = '''
<svg viewBox="0 0 24 24">
  <defs>
    <clipPath id="cp1"><rect x="0" y="0" width="24" height="24"/></clipPath>
    <mask id="m1"><circle cx="12" cy="12" r="10"/></mask>
    <symbol id="sym1"><g><path d="M0 0 L10 10"/></g></symbol>
  </defs>
  <clipPath id="cp2"><rect x="1" y="1" width="5" height="5"/></clipPath>
  <circle cx="12" cy="12" r="6" fill="#ff0000"/>
</svg>
''';
  final parsedSvg = ParsedSvgTree.parse(svgXml);
  _expect(
    parsedSvg != null && parsedSvg.shapes.length == 1,
    'ParsedSvgTree skips <defs>/<clipPath>/<mask>/<symbol> shapes and keeps visible shape',
  );

  print('pre4e_security_and_svg_test: all assertions passed');
}
