/// Pure-Dart deterministic file and folder ranker for Omni Launcher `fd` hits.
///
/// Ported from the `spotlight` branch (`file_rank.dart`, originally derived
/// from omarchy-spotlight's `FileRank.js`): scores files on name match tier
/// first, then subtracts depth and hidden-path penalties, with deterministic
/// path tie-breaking so parallel `fd` traversal order never leaks into UI.
library;

/// Name match tiers, best first.
abstract final class OmniFileTier {
  static const int exact = 6;
  static const int prefix = 5;
  static const int word = 4;
  static const int substring = 3;
  static const int metadata = 2;
  static const int residual = 1;

  /// One tier's distance from the next.
  static const int step = 10000;

  /// Narrow exact-to-prefix gap so a shallow near-complete name can beat an
  /// exact name buried deep inside a hidden/cache directory without disturbing
  /// any other tier boundary.
  static const int prefixGap = 200;
}

/// Raw file or folder candidate returned by `fd` or `find`.
typedef OmniFileHit = ({String path, String name, String dir, bool isDir});

final RegExp _kFileWordSep = RegExp(r'[^a-z0-9]+');
final RegExp _kFileWordChar = RegExp(r'[a-z0-9]');
final RegExp _kWhitespace = RegExp(r'\s+');

/// First letters of each alphanumeric word in [name]:
/// `"Visual Studio Code.txt"` yields `"vsct"`.
String omniFileAcronym(String name) {
  final out = StringBuffer();
  for (final part in name.toLowerCase().split(_kFileWordSep)) {
    if (part.isNotEmpty) out.write(part[0]);
  }
  return out.toString();
}

/// How well one search [term] matches a single file [name].
int omniFileNameTier(String name, String term) {
  final n = name.toLowerCase();
  final t = term.toLowerCase();
  if (t.isEmpty) return OmniFileTier.residual;
  if (n == t) return OmniFileTier.exact;
  if (n.startsWith(t)) return OmniFileTier.prefix;
  final index = n.indexOf(t);
  if (index < 0) {
    return omniFileAcronym(n).contains(t)
        ? OmniFileTier.metadata
        : OmniFileTier.residual;
  }
  return index > 0 && _kFileWordChar.hasMatch(n[index - 1])
      ? OmniFileTier.substring
      : OmniFileTier.word;
}

/// Combined tier across multiple [terms]: bounded by the weakest term so one
/// exact hit cannot mask a missing or weak sibling term.
int omniFileMatchTier(String name, List<String> terms) {
  var tier = OmniFileTier.exact;
  for (final term in terms) {
    final one = omniFileNameTier(name, term);
    if (one < tier) tier = one;
  }
  return tier;
}

/// Depth and hidden-path penalty below [root]: 150 per directory level,
/// 1500 for passing through a hidden directory, 500 for a hidden basename.
/// Always capped below [OmniFileTier.step].
int omniFilePathPenalty(String dir, String name, String root) {
  var base = root;
  while (base.endsWith('/') && base.length > 1) {
    base = base.substring(0, base.length - 1);
  }
  final relative = dir.startsWith(base) ? dir.substring(base.length) : dir;
  final segments = relative.split('/').where((s) => s.isNotEmpty);
  final hiddenAbove = segments.any((s) => s.startsWith('.'));
  final penalty =
      segments.length * 150 +
      (hiddenAbove ? 1500 : 0) +
      (name.startsWith('.') ? 500 : 0);
  return penalty < OmniFileTier.step ? penalty : OmniFileTier.step - 1;
}

int _tierBase(int tier) => tier == OmniFileTier.prefix
    ? OmniFileTier.exact * OmniFileTier.step - OmniFileTier.prefixGap
    : tier * OmniFileTier.step;

/// Ranks [hits] best-first for [pattern] searched under [root] with
/// deterministic case-insensitive then case-sensitive path tie-breaking.
List<OmniFileHit> rankOmniFiles(
  List<OmniFileHit> hits,
  String pattern,
  String root, {
  int maxTerms = 8,
}) {
  var terms = pattern
      .trim()
      .split(_kWhitespace)
      .where((s) => s.isNotEmpty)
      .toList();
  if (maxTerms > 0 && terms.length > maxTerms) {
    terms = terms.sublist(0, maxTerms);
  }
  final browsing = terms.isEmpty || (terms.length == 1 && terms.first == '.');

  final scored = <({OmniFileHit hit, int score})>[
    for (final hit in hits)
      (
        hit: hit,
        score:
            _tierBase(
              browsing ? OmniFileTier.exact : omniFileMatchTier(hit.name, terms),
            ) -
            omniFilePathPenalty(hit.dir, hit.name, root),
      ),
  ];
  scored.sort((a, b) {
    final score = b.score.compareTo(a.score);
    if (score != 0) return score;
    final lower = a.hit.path.toLowerCase().compareTo(b.hit.path.toLowerCase());
    if (lower != 0) return lower;
    return a.hit.path.compareTo(b.hit.path);
  });
  return <OmniFileHit>[for (final row in scored) row.hit];
}
