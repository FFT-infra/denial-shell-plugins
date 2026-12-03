import 'dart:math' as math;

/// Safe recursive-descent math expression evaluator.
///
/// Supports `+`, `-`, `*`, `/`, `%`, `^` (right-associative), parentheses `( )`,
/// implicit multiplication (`2(3+4)`, `2pi`), constants (`pi`, `e`), and
/// functions (`sqrt`, `sin`, `cos`, `tan`, `abs`, `log` base-10, `ln`).
/// Returns `null` on syntax errors, unknown symbols, division by zero, or
/// non-finite results.
///
/// Pure Dart (no Flutter import) so unit tests run directly under `dart`.
double? evaluateMathExpression(String expr) {
  final trimmed = expr.trim();
  if (trimmed.isEmpty) return null;
  final parser = _MathParser(trimmed);
  final value = parser.parse();
  if (value == null || !value.isFinite) return null;
  return value;
}

/// Formats a finite calculation result cleanly, stripping trailing `.0` for
/// whole numbers and normalizing `-0.0` to `'0'`.
String formatMathResult(double value) {
  if (!value.isFinite) return '';
  final normalized = value == 0.0 ? 0.0 : value;
  final rounded = normalized.roundToDouble();
  if (normalized.abs() < 1e15 && (normalized - rounded).abs() < 1e-11) {
    final intVal = rounded.toInt();
    return intVal == 0 ? '0' : '$intVal';
  }
  var text = normalized.toStringAsPrecision(10);
  if (!text.contains('e') && !text.contains('E') && text.contains('.')) {
    text = text.replaceFirst(RegExp(r'\.?0+$'), '');
  }
  return text == '-0' ? '0' : text;
}

class _MathParser {
  _MathParser(this.input);

  final String input;
  int _pos = 0;

  double? parse() {
    final result = _parseExpression();
    _skipWhitespace();
    if (result == null || _pos != input.length || !result.isFinite) {
      return null;
    }
    return result;
  }

  void _skipWhitespace() {
    while (_pos < input.length) {
      final ch = input.codeUnitAt(_pos);
      if (ch == 0x20 || ch == 0x09 || ch == 0x0a || ch == 0x0d) {
        _pos++;
      } else {
        break;
      }
    }
  }

  int? _peek() {
    _skipWhitespace();
    return _pos < input.length ? input.codeUnitAt(_pos) : null;
  }

  bool _matchChar(int codeUnit) {
    if (_peek() == codeUnit) {
      _pos++;
      return true;
    }
    return false;
  }

  double? _parseExpression() {
    var left = _parseTerm();
    if (left == null) return null;

    while (true) {
      if (_matchChar(0x2b /* + */)) {
        final right = _parseTerm();
        if (right == null) return null;
        left = left! + right;
      } else if (_matchChar(0x2d /* - */)) {
        final right = _parseTerm();
        if (right == null) return null;
        left = left! - right;
      } else {
        break;
      }
    }
    return left;
  }

  double? _parseTerm() {
    var left = _parseUnary();
    if (left == null) return null;

    while (true) {
      final next = _peek();
      if (next == 0x2a /* * */) {
        _pos++;
        final right = _parseUnary();
        if (right == null) return null;
        left = left! * right;
      } else if (next == 0x2f /* / */) {
        _pos++;
        final right = _parseUnary();
        if (right == null || right == 0.0) return null;
        left = left! / right;
      } else if (next == 0x25 /* % */) {
        _pos++;
        final right = _parseUnary();
        if (right == null || right == 0.0) return null;
        left = left! % right;
      } else if (next == 0x28 /* ( */ || _isIdentStart(next)) {
        // Implicit multiplication: `2(3+4)`, `(2)(3)`, `2pi`, `2sqrt(4)`.
        final right = _parseUnary();
        if (right == null) return null;
        left = left! * right;
      } else {
        break;
      }
    }
    return left;
  }

  double? _parseUnary() {
    if (_matchChar(0x2b /* + */)) return _parseUnary();
    if (_matchChar(0x2d /* - */)) {
      final value = _parseUnary();
      return value == null ? null : -value;
    }
    return _parsePower();
  }

  double? _parsePower() {
    final base = _parsePrimary();
    if (base == null) return null;
    if (_matchChar(0x5e /* ^ */)) {
      final exp = _parseUnary();
      if (exp == null) return null;
      final res = math.pow(base, exp).toDouble();
      return res.isFinite ? res : null;
    }
    return base;
  }

  double? _parsePrimary() {
    final ch = _peek();
    if (ch == null) return null;

    if (ch == 0x28 /* ( */) {
      _pos++;
      final inner = _parseExpression();
      if (inner == null || !_matchChar(0x29 /* ) */)) return null;
      return inner;
    }

    if (_isDigit(ch) || ch == 0x2e /* . */) {
      return _parseNumber();
    }

    if (_isIdentStart(ch)) {
      return _parseIdentifier();
    }

    return null;
  }

  double? _parseNumber() {
    _skipWhitespace();
    final start = _pos;
    var hasDigit = false;
    var hasDot = false;

    while (_pos < input.length) {
      final ch = input.codeUnitAt(_pos);
      if (_isDigit(ch)) {
        hasDigit = true;
        _pos++;
      } else if (ch == 0x2e /* . */ && !hasDot) {
        hasDot = true;
        _pos++;
      } else {
        break;
      }
    }
    if (!hasDigit) return null;

    // Optional scientific notation: `1e5`, `2.5E-3`. If `e`/`E` is directly
    // attached to a number without digits (e.g. `1e`, `1e+`), reject it as an
    // incomplete exponent rather than parsing `1 * e`.
    if (_pos < input.length) {
      final expChar = input.codeUnitAt(_pos);
      if (expChar == 0x65 /* e */ || expChar == 0x45 /* E */) {
        _pos++;
        if (_pos < input.length &&
            (input.codeUnitAt(_pos) == 0x2b ||
                input.codeUnitAt(_pos) == 0x2d)) {
          _pos++;
        }
        var expDigits = false;
        while (_pos < input.length && _isDigit(input.codeUnitAt(_pos))) {
          expDigits = true;
          _pos++;
        }
        if (!expDigits) {
          return null;
        }
      }
    }

    return double.tryParse(input.substring(start, _pos));
  }

  double? _parseIdentifier() {
    _skipWhitespace();
    final start = _pos;
    while (_pos < input.length && _isIdentPart(input.codeUnitAt(_pos))) {
      _pos++;
    }
    final name = input.substring(start, _pos).toLowerCase();

    if (_matchChar(0x28 /* ( */)) {
      final arg = _parseExpression();
      if (arg == null || !_matchChar(0x29 /* ) */)) return null;
      return switch (name) {
        'sqrt' => arg < 0 ? null : math.sqrt(arg),
        'sin' => math.sin(arg),
        'cos' => math.cos(arg),
        'tan' => math.tan(arg),
        'abs' => arg.abs(),
        'ln' => arg <= 0 ? null : math.log(arg),
        'log' => arg <= 0 ? null : math.log(arg) / math.ln10,
        _ => null,
      };
    }

    return switch (name) {
      'pi' => math.pi,
      'e' => math.e,
      _ => null,
    };
  }

  static bool _isDigit(int ch) => ch >= 0x30 && ch <= 0x39;

  static bool _isIdentStart(int? ch) =>
      ch != null && ((ch >= 0x61 && ch <= 0x7a) || (ch >= 0x41 && ch <= 0x5a));

  static bool _isIdentPart(int ch) => _isIdentStart(ch) || _isDigit(ch);
}
