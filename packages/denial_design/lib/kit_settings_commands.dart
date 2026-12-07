/// Pure-Dart command palette descriptors and fuzzy scorer for Settings
/// `Ctrl+K` / `/` quick actions.
library;

/// One executable inline quick action exposed in the Settings `Ctrl+K` bar.
class KitSettingsQuickCommand {
  const KitSettingsQuickCommand({
    required this.id,
    required this.label,
    required this.zhLabel,
    this.subtitle = '',
    this.zhSubtitle = '',
    this.iconName = 'bolt.fill',
    this.keywords = const <String>[],
    this.onExecute,
  });

  final String id;
  final String label;
  final String zhLabel;
  final String subtitle;
  final String zhSubtitle;
  final String iconName;
  final List<String> keywords;
  final void Function()? onExecute;

  String displayLabel({required bool chinese}) =>
      chinese && zhLabel.isNotEmpty ? zhLabel : label;

  String displaySubtitle({required bool chinese}) =>
      chinese && zhSubtitle.isNotEmpty ? zhSubtitle : subtitle;
}

/// Ranked quick command match returned by [kitMatchSettingsCommands].
class KitSettingsCommandMatch {
  const KitSettingsCommandMatch({
    required this.command,
    required this.score,
  });

  final KitSettingsQuickCommand command;
  final int score;
}

/// Scores and filters [commands] against [query].
/// When [query] is empty and [includeFeaturedWhenEmpty] is true, returns up to
/// [limit] featured commands in registration order for instant `Ctrl+K` display.
List<KitSettingsCommandMatch> kitMatchSettingsCommands(
  Iterable<KitSettingsQuickCommand> commands,
  String query, {
  int limit = 6,
  bool includeFeaturedWhenEmpty = false,
}) {
  final terms = query
      .trim()
      .toLowerCase()
      .split(RegExp(r'\s+'))
      .where((t) => t.isNotEmpty)
      .toList(growable: false);

  if (terms.isEmpty) {
    if (!includeFeaturedWhenEmpty) return const <KitSettingsCommandMatch>[];
    return <KitSettingsCommandMatch>[
      for (final cmd in commands.take(limit))
        KitSettingsCommandMatch(command: cmd, score: 1),
    ];
  }

  final out = <KitSettingsCommandMatch>[];
  for (final cmd in commands) {
    final en = cmd.label.toLowerCase();
    final zh = cmd.zhLabel.toLowerCase();
    final sub = '${cmd.subtitle} ${cmd.zhSubtitle}'.toLowerCase();
    final kw = cmd.keywords.join(' ').toLowerCase();
    final combined = '$en $zh $sub $kw ${cmd.id.toLowerCase()}';
    var score = 0;
    var ok = true;
    for (final term in terms) {
      if (!combined.contains(term)) {
        ok = false;
        break;
      }
      if (en == term || zh == term) {
        score += 48;
      } else if (en.startsWith(term) || zh.startsWith(term)) {
        score += 28;
      } else if (en.contains(term) || zh.contains(term)) {
        score += 18;
      } else if (kw.contains(term)) {
        score += 10;
      } else {
        score += 4;
      }
    }
    if (ok && score > 0) {
      out.add(KitSettingsCommandMatch(command: cmd, score: score));
    }
  }
  out.sort((a, b) => b.score.compareTo(a.score));
  if (limit > 0 && out.length > limit) {
    return out.sublist(0, limit);
  }
  return out;
}

/// Pure-Dart registry holding live executable Settings quick commands
/// registered by host shell packages (`denial_topbar_ui`, `denial_shell`).
class KitSettingsCommandRegistry {
  final List<KitSettingsQuickCommand> _commands = <KitSettingsQuickCommand>[];
  final List<void Function()> _listeners = <void Function()>[];

  List<KitSettingsQuickCommand> get all =>
      List<KitSettingsQuickCommand>.unmodifiable(_commands);

  void addListener(void Function() listener) => _listeners.add(listener);
  void removeListener(void Function() listener) => _listeners.remove(listener);

  void register(Iterable<KitSettingsQuickCommand> commands) {
    var changed = false;
    for (final cmd in commands) {
      final idx = _commands.indexWhere((c) => c.id == cmd.id);
      if (idx < 0) {
        _commands.add(cmd);
        changed = true;
      } else {
        _commands[idx] = cmd;
        changed = true;
      }
    }
    if (changed) {
      for (final l in List<void Function()>.of(_listeners)) {
        l();
      }
    }
  }
}

/// Shared registry of executable `Ctrl+K` quick actions inside Shell Settings.
final KitSettingsCommandRegistry kitSettingsCommands =
    KitSettingsCommandRegistry();
