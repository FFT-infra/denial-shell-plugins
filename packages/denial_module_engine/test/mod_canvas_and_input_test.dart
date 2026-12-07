import 'package:denial_module_engine/mod_schema.dart';
import 'package:denial_module_engine/shell_script_runtime.dart';

void _expect(bool cond, String msg) {
  if (!cond) throw StateError('mod_canvas_and_input_test failed: $msg');
}

void _testNodeRoundTrip() {
  final raw = <String, Object?>{
    'id': 'root_scroll',
    'kind': 'scroll',
    'direction': 'vertical',
    'maxHeight': 320,
    'shape': 'chamfer',
    'opacity': 0.92,
    'shortcuts': <Object?>[
      <String, Object?>{
        'keys': 'Ctrl+K',
        'action': <String, Object?>{'id': 'script.demo.focus'},
      },
    ],
    'contextMenu': <Object?>[
      <String, Object?>{
        'label': 'Refresh',
        'action': <String, Object?>{'id': 'weather.refresh'},
      },
      <String, Object?>{'divider': true},
      <String, Object?>{
        'label': 'Reboot',
        'danger': true,
        'action': <String, Object?>{'id': 'power.reboot'},
      },
    ],
    'onHoverEnter': <String, Object?>{'id': 'state.set', 'params': {'h': 1}},
    'onHoverExit': <String, Object?>{'id': 'system.exec'},
    'children': <Object?>[
      <String, Object?>{
        'id': 'gauge',
        'kind': 'canvas',
        'width': 120,
        'height': 80,
        'commands': <Object?>[
          <String, Object?>{'kind': 'rect', 'x': 0, 'y': 0, 'w': 120, 'h': 80},
          <String, Object?>{'kind': 'circle', 'x': 60, 'y': 40, 'r': 24},
          <String, Object?>{
            'kind': 'arc',
            'x': 20,
            'y': 10,
            'w': 80,
            'h': 60,
            'startAngle': -3.14,
            'sweepAngle': 2.1,
          },
          <String, Object?>{'kind': 'text', 'x': 60, 'y': 32, 'text': '72%'},
        ],
      },
      <String, Object?>{
        'id': 'search_in',
        'kind': 'input',
        'placeholder': 'Type command...',
        'value': 'abc',
        'autofocus': true,
        'onSubmit': <String, Object?>{'id': 'script.demo.run'},
      },
      <String, Object?>{
        'id': 'num_txt',
        'kind': 'text',
        'text': '12:34:56',
        'tabularFigures': true,
        'letterSpacing': 0.8,
        'maxLines': 1,
      },
    ],
  };

  final parsed = KitModNode.fromJson(raw);
  _expect(parsed.kind == KitModNodeKind.scroll, 'parses scroll kind');
  _expect(parsed.maxHeight == 320, 'parses maxHeight');
  _expect(parsed.shape == 'chamfer', 'parses shape');
  _expect((parsed.opacity! - 0.92).abs() < 1e-6, 'parses opacity');
  _expect(parsed.shortcuts.length == 1, 'parses shortcuts');
  _expect(parsed.contextMenu.length == 3, 'parses contextMenu with divider');
  _expect(parsed.children[0].kind == KitModNodeKind.canvas, 'parses canvas child');
  _expect(parsed.children[0].commands.length == 4, 'parses canvas commands');
  _expect(parsed.children[1].placeholder == 'Type command...', 'parses placeholder');
  _expect(parsed.children[1].onSubmit?.envelope?.id == 'script.demo.run', 'parses onSubmit');
  _expect(parsed.children[2].tabularFigures, 'parses tabularFigures');
  _expect(parsed.children[2].letterSpacing == 0.8, 'parses letterSpacing');
  _expect(parsed.children[2].maxLines == 1, 'parses maxLines');

  final roundTrip = KitModNode.fromJson(parsed.toJson());
  _expect(roundTrip.children[0].commands.length == 4, 'round-trips canvas cmds');
  _expect(roundTrip.shortcuts.first.keys == 'Ctrl+K', 'round-trips shortcut');
}

void _testCanvasCapAndPermissionSanitizer() {
  final badCmds = parseCanvasCommands(<Object?>[
    <String, Object?>{'kind': 'circle', 'x': double.nan, 'y': 10, 'r': 5},
    <String, Object?>{'kind': 'line', 'x1': 0, 'y1': double.infinity, 'x2': 10, 'y2': 10},
    for (var i = 0; i < 600; i++)
      <String, Object?>{'kind': 'circle', 'x': i, 'y': 10, 'r': 2},
  ]);
  _expect(
    badCmds.length == kMaxCanvasCommands,
    'drops NaN/Infinity commands and caps at $kMaxCanvasCommands',
  );

  final diags = <String>[];
  final tree = KitModNode.fromJson(<String, Object?>{
    'id': 'panel_root',
    'kind': 'column',
    'onHoverEnter': <String, Object?>{'id': 'state.set'},
    'onHoverExit': <String, Object?>{'id': 'system.exec'},
    'shortcuts': <Object?>[
      <String, Object?>{
        'keys': 'Ctrl+1',
        'action': <String, Object?>{'id': 'script.demo.safe'},
      },
      <String, Object?>{
        'keys': 'Ctrl+2',
        'action': <String, Object?>{'id': 'power.shutdown'},
      },
    ],
    'contextMenu': <Object?>[
      <String, Object?>{
        'label': 'Ok',
        'action': <String, Object?>{'id': 'weather.refresh'},
      },
      <String, Object?>{
        'label': 'Danger',
        'action': <String, Object?>{'id': 'power.reboot'},
      },
    ],
  });

  final cleaned = sanitizeScriptModNode(
    tree,
    const <String>{},
    diags,
    ownerPackId: 'demo',
  );
  _expect(cleaned.onHoverEnter != null, 'keeps safe onHoverEnter');
  _expect(cleaned.onHoverExit == null, 'strips unpermitted onHoverExit');
  _expect(cleaned.shortcuts.length == 1, 'strips unpermitted shortcut action');
  _expect(
    cleaned.contextMenu[0].action != null &&
        cleaned.contextMenu[1].action == null,
    'strips unpermitted action inside contextMenu entry',
  );
  _expect(diags.isNotEmpty, 'records permission sanitization diagnostics');
}

void main() {
  _testNodeRoundTrip();
  _testCanvasCapAndPermissionSanitizer();
  print('mod_canvas_and_input_test: ALL PASSED');
}
