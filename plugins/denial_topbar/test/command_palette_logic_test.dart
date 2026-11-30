import 'package:denial_topbar/src/command_palette_logic.dart';

void _expect(bool condition, String message) {
  if (!condition) throw StateError(message);
}

void main() {
  // Query prefix parsing.
  final cmd = parsePaletteQuery('  > htop -u alice ');
  _expect(cmd.prefix == PaletteQueryPrefix.command, 'command prefix');
  _expect(cmd.term == 'htop -u alice', 'command term trimmed');

  final clip = parsePaletteQuery('c: token');
  _expect(clip.prefix == PaletteQueryPrefix.clipboard, 'clipboard prefix');
  _expect(clip.term == 'token', 'clipboard term');

  final win = parsePaletteQuery('W: firefox');
  _expect(win.prefix == PaletteQueryPrefix.windows, 'windows prefix case-insensitive');
  _expect(win.term == 'firefox', 'windows term');

  final act = parsePaletteQuery('a: caffeine');
  _expect(act.prefix == PaletteQueryPrefix.actions, 'actions prefix');
  _expect(act.term == 'caffeine', 'actions term');

  final plain = parsePaletteQuery('terminal');
  _expect(plain.prefix == PaletteQueryPrefix.all, 'all prefix');
  _expect(plain.term == 'terminal', 'plain term');

  // Fuzzy matching & ranking.
  final exact = fuzzyMatchScore('firefox', 'Firefox');
  final prefix = fuzzyMatchScore('fire', 'Firefox');
  final subseq = fuzzyMatchScore('ffx', 'Firefox');
  final miss = fuzzyMatchScore('zzz', 'Firefox');
  _expect(exact != null && prefix != null && subseq != null, 'matches non-null');
  _expect(miss == null, 'non-subsequence rejected');
  _expect(exact! > prefix! && prefix > subseq!, 'score ordering exact > prefix > subseq');

  final ranked = rankPaletteItems<String>(
    const <String>['System Settings', 'Settings Sync', 'Firefox'],
    'set',
    (s) => s,
  );
  _expect(ranked.length == 2, 'only matching items kept');
  _expect(ranked.first == 'Settings Sync', 'prefix beats non-prefix');

  // Calculator detection ignores plain numbers and evaluates real math.
  _expect(paletteCalculatorResult('42') == null, 'bare number ignored');
  _expect(paletteCalculatorResult('12 * 3 + 4') == '40', 'evaluates math');
  _expect(paletteCalculatorResult('sqrt(81)') == '9', 'evaluates sqrt');
}
