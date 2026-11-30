import 'dart:io';

import 'package:denial_topbar/src/workspace_names.dart';

void main() {
  _testStyles();
  _testCustomNamesAndFormatting();
  _testJsonSerialization();
  stdout.writeln('All workspace names tests passed.');
}

void _testStyles() {
  _expect(
    WorkspaceLabelStyle.parse('roman') == WorkspaceLabelStyle.roman,
    'parses roman style',
  );
  _expect(
    WorkspaceLabelStyle.parse('kanji') == WorkspaceLabelStyle.kanji,
    'parses kanji style',
  );
  _expect(
    WorkspaceLabelStyle.parse('pills') == WorkspaceLabelStyle.pills,
    'parses pills style',
  );
  _expect(
    WorkspaceLabelStyle.parse('unknown', fallback: WorkspaceLabelStyle.numbers) ==
        WorkspaceLabelStyle.numbers,
    'unknown style falls back cleanly',
  );

  _expect(WorkspaceNames.toRoman(1) == 'I', 'roman 1');
  _expect(WorkspaceNames.toRoman(4) == 'IV', 'roman 4');
  _expect(WorkspaceNames.toRoman(9) == 'IX', 'roman 9');
  _expect(WorkspaceNames.toRoman(14) == 'XIV', 'roman 14');
  _expect(WorkspaceNames.toRoman(42) == 'XLII', 'roman 42');
  _expect(WorkspaceNames.toRoman(0) == '0', 'roman out of range fallback');

  _expect(WorkspaceNames.toKanji(1) == '一', 'kanji 1');
  _expect(WorkspaceNames.toKanji(10) == '十', 'kanji 10');
  _expect(WorkspaceNames.toKanji(12) == '十二', 'kanji 12');
  _expect(WorkspaceNames.toKanji(20) == '二十', 'kanji 20');
  _expect(WorkspaceNames.toKanji(35) == '三十五', 'kanji 35');
  _expect(WorkspaceNames.toKanji(100) == '100', 'kanji out of range fallback');

  _expect(
    WorkspaceNames.formatIndex(3, WorkspaceLabelStyle.dots) == '•',
    'dots format index',
  );
  _expect(
    WorkspaceNames.formatIndex(3, WorkspaceLabelStyle.numbers) == '3',
    'numbers format index',
  );
  _expect(
    WorkspaceNames.formatIndex(3, WorkspaceLabelStyle.roman) == 'III',
    'roman format index',
  );
  _expect(
    WorkspaceNames.formatIndex(3, WorkspaceLabelStyle.kanji) == '三',
    'kanji format index',
  );
  _expect(
    WorkspaceNames.formatIndex(3, WorkspaceLabelStyle.pills) == '3',
    'pills format index',
  );
}

void _testCustomNamesAndFormatting() {
  final names = WorkspaceNames.sanitize(const <int, String>{
    3: '  Chat  ',
    1: 'Code',
    0: 'InvalidZero',
    -2: 'InvalidNeg',
    2: '   ',
  });
  _expect(names.length == 2, 'drops blank and non-positive keys');
  _expect(names.keys.toList().join(',') == '1,3', 'sorts keys ascending');
  _expect(WorkspaceNames.customName(names, 1) == 'Code', 'finds custom name');
  _expect(WorkspaceNames.customName(names, 2) == null, 'blank name is null');

  final updated = WorkspaceNames.withName(names, 2, ' Web ');
  _expect(updated[2] == 'Web', 'withName trims and sets');
  final removed = WorkspaceNames.withName(updated, 1, '   ');
  _expect(!removed.containsKey(1), 'withName blank removes entry');

  _expect(
    WorkspaceNames.formatLabel(
          1,
          style: WorkspaceLabelStyle.roman,
          names: names,
        ) ==
        'Code',
    'formatLabel prefers custom name',
  );
  _expect(
    WorkspaceNames.formatLabel(
          2,
          style: WorkspaceLabelStyle.roman,
          names: names,
        ) ==
        'II',
    'formatLabel falls back to style when unnamed',
  );
  _expect(
    WorkspaceNames.formatLabel(
          3,
          names: const <int, String>{3: 'LongWorkspaceName'},
          maxCustomLength: 6,
        ) ==
        'LongW…',
    'truncates custom label at maxCustomLength',
  );
  _expect(
    WorkspaceNames.formatCardTitle(
          2,
          names: names,
          style: WorkspaceLabelStyle.roman,
        ) ==
        'Desktop II',
    'card title uses prefix + style when unnamed',
  );
  _expect(
    WorkspaceNames.formatCardTitle(
          1,
          names: names,
          style: WorkspaceLabelStyle.roman,
        ) ==
        'Code',
    'card title uses custom name when set',
  );
}

void _testJsonSerialization() {
  final parsed = WorkspaceNames.fromJson(<String, Object?>{
    '3': ' Music ',
    '1': 'Term',
    '0': 'BadIndex',
    'abc': 'NotAnInt',
    '2': 123,
    '4': '   ',
  });
  _expect(parsed.length == 2, 'safely ignores malformed JSON entries');
  _expect(parsed[1] == 'Term' && parsed[3] == 'Music', 'valid entries kept');

  final jsonMap = WorkspaceNames.toJson(parsed);
  _expect(
    jsonMap.keys.toList().join(',') == '1,3' && jsonMap['3'] == 'Music',
    'toJson produces sorted string-keyed map',
  );

  final encoded = WorkspaceNames.encodeJsonString(parsed);
  final roundtrip = WorkspaceNames.fromJson(encoded);
  _expect(
    roundtrip[1] == 'Term' && roundtrip[3] == 'Music',
    'JSON string encode/decode roundtrip',
  );

  _expect(WorkspaceNames.fromJson('not valid json').isEmpty, 'bad JSON string safe');
  _expect(WorkspaceNames.fromJson(42).isEmpty, 'non-map JSON safe');
}

void _expect(bool condition, String message) {
  if (!condition) {
    stderr.writeln('FAILED: $message');
    exit(1);
  }
}
