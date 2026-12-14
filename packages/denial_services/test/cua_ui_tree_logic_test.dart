import 'package:denial_services/cua_ui_tree_logic.dart';

void _expect(bool cond, String msg) {
  if (!cond) throw StateError('FAIL: $msg');
}

void main() {
  // 1. Token formatting and parsing.
  final tok = CuaUiTreeLogic.formatToken(7, 42);
  _expect(tok == 'shell_7:42', 'formatToken produces shell_<snap>:<node>');
  final parsed = CuaUiTreeLogic.parseToken(tok);
  _expect(
    parsed != null && parsed.snapshotId == 7 && parsed.nodeId == 42,
    'parseToken parses shell_<snap>:<node>',
  );
  final bare = CuaUiTreeLogic.parseToken('99');
  _expect(
    bare != null && bare.snapshotId == null && bare.nodeId == 99,
    'parseToken accepts bare integer node id',
  );
  _expect(
    CuaUiTreeLogic.parseToken('bad:token') == null,
    'parseToken rejects non-integer node id',
  );

  // 2. Action alias normalization.
  _expect(CuaUiTreeLogic.normalizeAction('click') == 'tap', 'click -> tap');
  _expect(
    CuaUiTreeLogic.normalizeAction('right_click') == 'longPress',
    'right_click -> longPress',
  );
  _expect(
    CuaUiTreeLogic.normalizeAction('set_value') == 'setText',
    'set_value -> setText',
  );
  _expect(
    CuaUiTreeLogic.normalizeAction('unknown_verb') == null,
    'unknown action returns null',
  );

  // 3. Filtering & compact markdown formatting.
  final nodes = <CuaUiNode>[
    const CuaUiNode(
      nodeId: 10,
      token: 'shell_1:10',
      role: 'button',
      label: 'Firefox',
      value: '1',
      bounds: CuaUiRect(x: 740, y: 956, width: 44, height: 44),
      actions: <String>['tap'],
      selected: true,
    ),
    const CuaUiNode(
      nodeId: 11,
      token: 'shell_1:11',
      role: 'label',
      label: 'Clock 12:00',
      bounds: CuaUiRect(x: 1400, y: 4, width: 80, height: 22),
      actions: <String>[],
    ),
    const CuaUiNode(
      nodeId: 12,
      token: 'shell_1:12',
      role: 'toggle',
      label: 'Wi-Fi',
      value: 'Connected',
      bounds: CuaUiRect(x: 1100, y: 80, width: 140, height: 56),
      actions: <String>['tap'],
      toggled: true,
    ),
  ];

  final interactive = CuaUiTreeLogic.filterNodes(nodes, onlyInteractive: true);
  _expect(interactive.length == 2, 'onlyInteractive excludes static label');

  final matched = CuaUiTreeLogic.filterNodes(nodes, query: 'wi-fi');
  _expect(
    matched.length == 1 && matched.first.nodeId == 12,
    'case-insensitive query matches Wi-Fi toggle',
  );

  final md = CuaUiTreeLogic.formatMarkdown(matched);
  _expect(
    md.contains('[12] toggle "Wi-Fi"') &&
        md.contains('(toggled)') &&
        md.contains('[actions=[tap]]'),
    'markdown formatting mirrors cua tree output',
  );

  print('PASS: cua_ui_tree_logic_test');
}
