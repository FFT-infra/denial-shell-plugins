import 'dart:math' as math;

/// Result of evaluating a KRunner arithmetic expression.
final class PlasmaMathResult {
  const PlasmaMathResult({required this.expression, required this.formatted});

  /// Normalized expression shown beneath the answer (for example `1024 * 8`).
  final String expression;

  /// Human-readable numeric answer (for example `8192` or `2.5`).
  final String formatted;
}

/// Evaluates a safe arithmetic expression for Plasma KRunner's Calculator
/// runner.
///
/// Supports `+`, `-`, `*`, `/`, `%`, `^`, parentheses, unary signs, decimal
/// numbers, Unicode `×`/`÷`, and an optional leading or trailing `=`. Plain
/// numbers without an operator or `=` prefix return `null` so typing a single
/// digit does not crowd out application results.
PlasmaMathResult? plasmaEvaluateMath(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty || trimmed.length > 96) return null;

  var forced = false;
  var source = trimmed;
  if (source.startsWith('=')) {
    forced = true;
    source = source.substring(1).trim();
  }
  if (source.endsWith('=')) {
    forced = true;
    source = source.substring(0, source.length - 1).trim();
  }
  if (source.isEmpty) return null;

  final normalized = source
      .replaceAll('×', '*')
      .replaceAll('÷', '/')
      .replaceAll('−', '-');

  final parser = _MathParser(normalized);
  final value = parser.parse();
  if (value == null || !value.isFinite || value.isNaN) return null;
  if (!forced && !parser.sawOperator) return null;

  return PlasmaMathResult(
    expression: normalized,
    formatted: _formatNumber(value),
  );
}

String _formatNumber(double value) {
  final cleaned = value == 0 ? 0.0 : value;
  final rounded = cleaned.roundToDouble();
  if ((cleaned - rounded).abs() < 1e-10 && rounded.abs() < 1e15) {
    return rounded.toInt().toString();
  }
  final fixed = cleaned.toStringAsFixed(6);
  return fixed.replaceFirst(RegExp(r'\.?0+$'), '');
}

final class _MathParser {
  _MathParser(this.input);

  final String input;
  int _pos = 0;
  bool sawOperator = false;

  double? parse() {
    try {
      final result = _parseAddSub();
      _skipSpaces();
      if (_pos != input.length) return null;
      return result;
    } on FormatException {
      return null;
    }
  }

  void _skipSpaces() {
    while (_pos < input.length && input.codeUnitAt(_pos) == 0x20) {
      _pos++;
    }
  }

  int? _peek() {
    _skipSpaces();
    if (_pos >= input.length) return null;
    return input.codeUnitAt(_pos);
  }

  double _parseAddSub() {
    var left = _parseMulDiv();
    while (true) {
      final ch = _peek();
      if (ch == 0x2B /* + */) {
        _pos++;
        sawOperator = true;
        left += _parseMulDiv();
      } else if (ch == 0x2D /* - */) {
        _pos++;
        sawOperator = true;
        left -= _parseMulDiv();
      } else {
        break;
      }
    }
    return left;
  }

  double _parseMulDiv() {
    var left = _parsePower();
    while (true) {
      final ch = _peek();
      if (ch == 0x2A /* * */) {
        _pos++;
        sawOperator = true;
        left *= _parsePower();
      } else if (ch == 0x2F /* / */) {
        _pos++;
        sawOperator = true;
        final right = _parsePower();
        if (right == 0) throw const FormatException('division by zero');
        left /= right;
      } else if (ch == 0x25 /* % */) {
        _pos++;
        sawOperator = true;
        final right = _parsePower();
        if (right == 0) throw const FormatException('modulo by zero');
        left %= right;
      } else {
        break;
      }
    }
    return left;
  }

  double _parsePower() {
    final base = _parseUnary();
    final ch = _peek();
    if (ch == 0x5E /* ^ */) {
      _pos++;
      sawOperator = true;
      final exponent = _parsePower();
      return math.pow(base, exponent).toDouble();
    }
    return base;
  }

  double _parseUnary() {
    final ch = _peek();
    if (ch == 0x2B /* + */) {
      _pos++;
      return _parseUnary();
    }
    if (ch == 0x2D /* - */) {
      _pos++;
      return -_parseUnary();
    }
    return _parsePrimary();
  }

  double _parsePrimary() {
    final ch = _peek();
    if (ch == null) throw const FormatException('unexpected end');
    if (ch == 0x28 /* ( */) {
      _pos++;
      final value = _parseAddSub();
      if (_peek() != 0x29 /* ) */) {
        throw const FormatException('missing closing parenthesis');
      }
      _pos++;
      return value;
    }
    return _parseNumber();
  }

  double _parseNumber() {
    _skipSpaces();
    final start = _pos;
    var hasDigit = false;
    var hasDot = false;
    while (_pos < input.length) {
      final code = input.codeUnitAt(_pos);
      if (code >= 0x30 && code <= 0x39) {
        hasDigit = true;
        _pos++;
      } else if (code == 0x2E /* . */ && !hasDot) {
        hasDot = true;
        _pos++;
      } else {
        break;
      }
    }
    if (!hasDigit) throw const FormatException('expected number');
    final parsed = double.tryParse(input.substring(start, _pos));
    if (parsed == null) throw const FormatException('invalid number');
    return parsed;
  }
}
