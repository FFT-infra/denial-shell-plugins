import 'dart:io';

import 'package:denial_topbar_ui/src/launcher/omni_file_rank.dart';
import 'package:denial_topbar_ui/src/launcher/omni_launcher_models.dart';
import 'package:denial_topbar_ui/src/launcher/omni_pinyin.dart';

void _expect(bool condition, String message) {
  if (!condition) throw StateError('omni_spotlight_search_test: $message');
}

void _same(Object? got, Object? want, String label) {
  if (got != want) {
    throw StateError('omni_spotlight_search_test ($label): got $got, want $want');
  }
}

OmniFileHit _file(String path, [bool isDir = false]) {
  final slash = path.lastIndexOf('/');
  return (
    path: path,
    name: path.substring(slash + 1),
    dir: slash > 0 ? path.substring(0, slash) : '/',
    isDir: isDir,
  );
}

void main() {
  // 1. Pinyin reading coverage (absorbed from spotlight branch).
  _same(omniPinyinOf('中文'), 'zhongwen zw', 'two-character word');
  _same(omniPinyinOf('中文输入'), 'zhongwenshuru zwsr', 'four-character initials');
  _same(omniPinyinOf('你好'), 'nihao nh', 'common greeting');
  _same(omniPinyinOf(''), '', 'empty');
  _same(omniPinyinOf('Firefox'), '', 'plain Latin');
  _same(omniPinyinOf('笔记 notes'), 'biji bj', 'runs separated at Latin');
  _same(omniPinyinOf('a中b文c'), 'zhong z wen w', 'each run separate');
  _same(omniPinyinOf('中a文'), 'zhong z wen w', 'Latin breaks run');
  _same(omniPinyinOf('，。'), '', 'punctuation has no reading');
  _same(omniPinyinOf('绿'), 'lv l', 'lv preserved');
  _same(omniPinyinOf('女'), 'nv n', 'nv preserved');
  _same(omniSearchablePinyinText('Firefox'), 'Firefox', 'Latin untouched');
  _same(omniSearchablePinyinText('笔记'), '笔记 biji bj', 'Chinese + readings');
  _same(omniSearchablePinyinText(''), '', 'empty untouched');
  _same(omniHasChinese('笔记'), true, 'Chinese covered');
  _same(omniHasChinese('Firefox'), false, 'Latin not covered');
  _same(omniHasChinese('中a'), true, 'single char enough');
  _same(omniPinyinOf('中'), 'zhong z', 'single char reading');
  _same(omniHasChinese('\u{9FFF}'), true, 'block upper bound covered');
  _same(omniHasChinese('\u{20000}'), false, 'past block uncovered');

  // 2. Acronym, pinyin, and multi-term scoring in OmniFrecencyStore.
  _same(omniAcronymOf('Visual Studio Code'), 'vsc', 'acronym extraction');
  final exact = OmniFrecencyStore.fuzzyTextScore('firefox', 'Firefox');
  final prefix = OmniFrecencyStore.fuzzyTextScore('fire', 'Firefox');
  final word = OmniFrecencyStore.fuzzyTextScore('studio', 'Visual Studio Code');
  final acronym = OmniFrecencyStore.fuzzyTextScore('vsc', 'Visual Studio Code');
  final pinyinFull = OmniFrecencyStore.fuzzyTextScore('shezhi', '设置');
  final pinyinInit = OmniFrecencyStore.fuzzyTextScore('sz', '设置');
  final pinyinPrefix = OmniFrecencyStore.fuzzyTextScore('zhong', '中文输入');
  final multiTerm = OmniFrecencyStore.fuzzyTextScore(
    'visual code',
    'Visual Studio Code',
  );
  final multiAcross = OmniFrecencyStore.fuzzyTextScore(
    'fire browser',
    'Firefox',
    secondary: 'web browser internet',
  );
  final multiMiss = OmniFrecencyStore.fuzzyTextScore(
    'visual nonexistent',
    'Visual Studio Code',
  );
  final secPinyin = OmniFrecencyStore.fuzzyTextScore(
    'shezhi',
    'Settings',
    secondary: '系统设置',
  );

  _expect(exact > prefix, 'exact beats prefix');
  _expect(prefix > word, 'prefix beats word start');
  _expect(acronym > 0, 'acronym vsc matches Visual Studio Code');
  _expect(pinyinFull > 0, 'full pinyin matches Chinese title');
  _expect(
    pinyinFull > OmniFrecencyStore.fuzzyTextScore('shezhi', 'WeTypeX 设置'),
    'exact whole-title Chinese pinyin outranks mixed suffix match',
  );
  _expect(pinyinInit > 0, 'pinyin initials match Chinese title');
  _expect(pinyinPrefix > 0, 'pinyin prefix matches Chinese title');
  _expect(multiTerm > 0, 'multi-term query matches title words');
  _expect(multiAcross > 0, 'multi-term query spans title and metadata');
  _same(multiMiss, 0, 'missing term rejects multi-term match');
  _expect(secPinyin > 0, 'secondary Chinese metadata matches pinyin');
  _same(
    OmniFrecencyStore.fuzzyTextScore('zhong', 'Firefox', secondary: 'browser'),
    0,
    'Latin candidate does not falsely match Chinese pinyin',
  );

  // 3. Deterministic file ranking (absorbed from spotlight file_rank_test).
  _same(omniFileNameTier('Downloads', 'downloads'), OmniFileTier.exact, 'file exact');
  _same(omniFileNameTier('Downloads', 'Down'), OmniFileTier.prefix, 'file prefix');
  _same(omniFileNameTier('my_notes.txt', 'notes'), OmniFileTier.word, 'file word');
  _same(omniFileNameTier('mynotes.txt', 'notes'), OmniFileTier.substring, 'file sub');
  _same(
    omniFileNameTier('Visual Studio Code.desktop', 'vsc'),
    OmniFileTier.metadata,
    'file acronym',
  );
  _same(omniFileNameTier('report.txt', 'docs'), OmniFileTier.residual, 'file miss');
  _same(
    omniFileMatchTier('PMJ Analise Investimentos.xlsx', <String>['pmj', 'xls']),
    OmniFileTier.word,
    'weakest term governs tier',
  );
  _same(
    omniFileMatchTier('PMJ Analise Investimentos.xlsx', <String>['pmj', 'doc']),
    OmniFileTier.residual,
    'one missing term drops to residual',
  );

  _same(omniFilePathPenalty('/tmp/test_root', 'a.txt', '/tmp/test_root'), 0, 'root penalty');
  _same(omniFilePathPenalty('/tmp/test_root/docs', 'a.txt', '/tmp/test_root'), 150, '1 level');
  _same(
    omniFilePathPenalty('/tmp/test_root/.config', 'a.txt', '/tmp/test_root'),
    1650,
    'hidden dir penalty',
  );
  _same(omniFilePathPenalty('/tmp/test_root', '.bashrc', '/tmp/test_root'), 500, 'hidden file');

  // Shallow prefix beats exact hit buried in hidden cache directory.
  final deepExact = _file('/tmp/test_root/.cache/app/notes');
  final shallowPrefix = _file('/tmp/test_root/notes.md');
  _same(
    rankOmniFiles(
      <OmniFileHit>[deepExact, shallowPrefix],
      'notes',
      '/tmp/test_root',
    ).first.path,
    shallowPrefix.path,
    'shallow prefix beats hidden-cache exact hit',
  );

  // Deterministic tie-breaking independent of fd traversal order.
  final upper = _file('/tmp/test_root/Downloads');
  final lower = _file('/tmp/test_root/downloads');
  final forward = rankOmniFiles(
    <OmniFileHit>[upper, lower],
    'downloads',
    '/tmp/test_root',
  );
  final reversed = rankOmniFiles(
    <OmniFileHit>[lower, upper],
    'downloads',
    '/tmp/test_root',
  );
  _same(
    forward.map((h) => h.path).toList().join(','),
    reversed.map((h) => h.path).toList().join(','),
    'deterministic regardless of input order',
  );

  // Browsing mode still favors shallower entries.
  final deep = _file('/tmp/test_root/Devs/a/b/c/thing.txt');
  final shallow = _file('/tmp/test_root/Devs/project', true);
  _same(
    rankOmniFiles(<OmniFileHit>[deep, shallow], '.', '/tmp/test_root/Devs').first.path,
    shallow.path,
    'browsing favors shallow paths',
  );

  // 4. Persona-adaptive launcher skin resolution.
  _same(
    resolveOmniLauncherSkin(configuredSkin: 'auto', presetId: 'mac'),
    OmniLauncherSkin.spotlight,
    'mac auto skin',
  );
  _same(
    resolveOmniLauncherSkin(configuredSkin: 'auto', presetId: 'taskbar'),
    OmniLauncherSkin.fluent,
    'taskbar auto skin',
  );
  _same(
    resolveOmniLauncherSkin(configuredSkin: 'auto', presetId: 'omarchy'),
    OmniLauncherSkin.terminal,
    'omarchy auto skin',
  );
  _same(
    resolveOmniLauncherSkin(configuredSkin: 'auto', presetId: 'material'),
    OmniLauncherSkin.bento,
    'material auto skin',
  );
  _same(
    resolveOmniLauncherSkin(configuredSkin: 'terminal', presetId: 'mac'),
    OmniLauncherSkin.terminal,
    'explicit skin overrides preset auto skin',
  );

  stdout.writeln('All omni_spotlight_search_test cases passed.');
}
