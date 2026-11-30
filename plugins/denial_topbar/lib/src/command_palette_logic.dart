import 'calculator_eval.dart';

/// Supported command palette entry categories.
enum PaletteEntryKind { app, window, calculator, action, clipboard, command }

/// Prefix filters supported in the unified Command Palette.
enum PaletteQueryPrefix { all, command, clipboard, windows, actions }

/// Parsed query string and active prefix filter.
class ParsedPaletteQuery {
  const ParsedPaletteQuery({
    required this.prefix,
    required this.term,
    required this.raw,
  });

  final PaletteQueryPrefix prefix;
  final String term;
  final String raw;
}

/// Parses a user query for quick prefixes (`>`, `c:`, `w:`, `a:`).
ParsedPaletteQuery parsePaletteQuery(String input) {
  final raw = input;
  final trimmed = input.trimLeft();
  if (trimmed.startsWith('>')) {
    return ParsedPaletteQuery(
      prefix: PaletteQueryPrefix.command,
      term: trimmed.substring(1).trim(),
      raw: raw,
    );
  }
  final lower = trimmed.toLowerCase();
  if (lower.startsWith('c:')) {
    return ParsedPaletteQuery(
      prefix: PaletteQueryPrefix.clipboard,
      term: trimmed.substring(2).trim(),
      raw: raw,
    );
  }
  if (lower.startsWith('w:')) {
    return ParsedPaletteQuery(
      prefix: PaletteQueryPrefix.windows,
      term: trimmed.substring(2).trim(),
      raw: raw,
    );
  }
  if (lower.startsWith('a:')) {
    return ParsedPaletteQuery(
      prefix: PaletteQueryPrefix.actions,
      term: trimmed.substring(2).trim(),
      raw: raw,
    );
  }
  return ParsedPaletteQuery(
    prefix: PaletteQueryPrefix.all,
    term: trimmed.trim(),
    raw: raw,
  );
}

/// Computes a fuzzy subsequence match score for [query] against [target], or
/// returns `null` when [query] is not a subsequence of [target].
int? fuzzyMatchScore(String query, String target) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return 0;
  final t = target.toLowerCase();
  if (t.isEmpty) return null;

  if (t == q) return 10000 - t.length;
  if (t.startsWith(q)) return 6000 - (t.length - q.length);

  var qi = 0;
  var score = 0;
  var consecutive = 0;
  var firstMatch = -1;

  for (var ti = 0; ti < t.length && qi < q.length; ti++) {
    if (t.codeUnitAt(ti) == q.codeUnitAt(qi)) {
      if (firstMatch < 0) firstMatch = ti;
      consecutive++;
      final wordBoundary =
          ti == 0 ||
          t[ti - 1] == ' ' ||
          t[ti - 1] == '-' ||
          t[ti - 1] == '_' ||
          t[ti - 1] == '.';
      score += 40 + (consecutive * 25) + (wordBoundary ? 60 : 0);
      qi++;
    } else {
      consecutive = 0;
    }
  }
  if (qi != q.length) return null;

  final directIdx = t.indexOf(q);
  if (directIdx >= 0) {
    score += 1200 - (directIdx * 4);
  }
  score -= (firstMatch * 2) + (t.length - q.length);
  return score;
}

/// Returns a formatted calculator result when [term] is a valid non-trivial math
/// expression (e.g. `2+2`, `sqrt(81)`), or `null` for plain bare numbers.
String? paletteCalculatorResult(String term) {
  final trimmed = term.trim();
  if (trimmed.isEmpty) return null;
  if (RegExp(r'^[+-]?\d+(?:\.\d+)?$').hasMatch(trimmed)) {
    return null;
  }
  final value = evaluateMathExpression(trimmed);
  if (value == null) return null;
  final formatted = formatMathResult(value);
  return formatted.isEmpty ? null : formatted;
}

/// Ranks [items] matching [query] using [fuzzyMatchScore] across label,
/// subtitle, and optional keywords. Deterministic tie-break by original order.
List<T> rankPaletteItems<T>(
  Iterable<T> items,
  String query,
  String Function(T item) labelOf, {
  String Function(T item)? subtitleOf,
  List<String> Function(T item)? keywordsOf,
  int Function(T item)? basePriorityOf,
}) {
  final q = query.trim();
  final list = items.toList(growable: false);
  if (q.isEmpty) return list;

  final scored = <({T item, int score, int index})>[];
  for (var i = 0; i < list.length; i++) {
    final item = list[i];
    final labelScore = fuzzyMatchScore(q, labelOf(item));
    final sub = subtitleOf?.call(item);
    final subScore = sub == null || sub.isEmpty
        ? null
        : fuzzyMatchScore(q, sub);
    int? kwBest;
    if (keywordsOf != null) {
      for (final kw in keywordsOf(item)) {
        final s = fuzzyMatchScore(q, kw);
        if (s != null && (kwBest == null || s > kwBest)) {
          kwBest = s;
        }
      }
    }
    int? best;
    if (labelScore != null) best = labelScore + 400;
    if (subScore != null) {
      final adj = subScore + 120;
      if (best == null || adj > best) best = adj;
    }
    if (kwBest != null) {
      final adj = kwBest + 80;
      if (best == null || adj > best) best = adj;
    }
    if (best != null) {
      final base = basePriorityOf?.call(item) ?? 0;
      scored.add((item: item, score: best + base, index: i));
    }
  }
  scored.sort((a, b) {
    final cmp = b.score.compareTo(a.score);
    return cmp != 0 ? cmp : a.index.compareTo(b.index);
  });
  return <T>[for (final entry in scored) entry.item];
}
