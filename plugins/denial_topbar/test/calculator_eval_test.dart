import 'dart:io';
import 'dart:math' as math;

import 'package:denial_topbar/src/calculator_eval.dart';

void main() {
  _testArithmeticAndPrecedence();
  _testPowersAndImplicitMultiplication();
  _testFunctionsAndConstants();
  _testInvalidExpressions();
  _testFormatting();
  stdout.writeln('All calculator evaluator tests passed.');
}

void _testArithmeticAndPrecedence() {
  _expectClose(evaluateMathExpression('1 + 2 * 3'), 7.0, 'precedence * over +');
  _expectClose(evaluateMathExpression('(1 + 2) * 3'), 9.0, 'parentheses');
  _expectClose(evaluateMathExpression('10 - 3 - 2'), 5.0, 'left-assoc -');
  _expectClose(evaluateMathExpression('18 / 3 / 2'), 3.0, 'left-assoc /');
  _expectClose(evaluateMathExpression('10 % 3'), 1.0, 'modulo %');
  _expectClose(evaluateMathExpression('-5 + 8'), 3.0, 'unary minus');
  _expectClose(evaluateMathExpression('--4'), 4.0, 'double unary minus');
  _expectClose(evaluateMathExpression('+3.5 * 2'), 7.0, 'unary plus & decimals');
  _expectClose(evaluateMathExpression('1e3 + 2.5e2'), 1250.0, 'scientific notation');
}

void _testPowersAndImplicitMultiplication() {
  _expectClose(evaluateMathExpression('2^3^2'), 512.0, 'right-associative ^');
  _expectClose(evaluateMathExpression('-2^2'), -4.0, 'unary binds looser than ^');
  _expectClose(evaluateMathExpression('(-2)^2'), 4.0, 'parenthesized base ^');
  _expectClose(evaluateMathExpression('2(3 + 4)'), 14.0, 'implicit mul num(expr)');
  _expectClose(evaluateMathExpression('(2 + 1)(3 + 1)'), 12.0, 'implicit mul (a)(b)');
  _expectClose(evaluateMathExpression('2pi'), 2 * math.pi, 'implicit mul 2pi');
}

void _testFunctionsAndConstants() {
  _expectClose(evaluateMathExpression('sqrt(16)'), 4.0, 'sqrt');
  _expectClose(evaluateMathExpression('abs(-42.5)'), 42.5, 'abs');
  _expectClose(evaluateMathExpression('sin(pi / 2)'), 1.0, 'sin(pi/2)');
  _expectClose(evaluateMathExpression('cos(0)'), 1.0, 'cos(0)');
  _expectClose(evaluateMathExpression('tan(0)'), 0.0, 'tan(0)');
  _expectClose(evaluateMathExpression('ln(e)'), 1.0, 'ln(e)');
  _expectClose(evaluateMathExpression('2*e'), 2 * math.e, 'explicit 2*e');
  _expectClose(evaluateMathExpression('(2)e'), 2 * math.e, 'implicit (2)e');
  _expectClose(evaluateMathExpression('log(1000)'), 3.0, 'log base 10');
  _expectClose(evaluateMathExpression('2sqrt(9)'), 6.0, 'implicit mul 2sqrt(9)');
}

void _testInvalidExpressions() {
  for (final bad in const <String>[
    '',
    '   ',
    '1 / 0',
    '5 % 0',
    'sqrt(-1)',
    'ln(0)',
    'ln(-5)',
    'log(0)',
    '2 +',
    '(1 + 2',
    '1 + 2)',
    'foo(4)',
    'xyz',
    '1e',
    '1e+',
    '2.5E-',
  ]) {
    _expect(
      evaluateMathExpression(bad) == null,
      'rejects invalid expression: "$bad"',
    );
  }
}

void _testFormatting() {
  _expect(formatMathResult(42.0) == '42', 'strips .0 for integer');
  _expect(formatMathResult(-0.0) == '0', 'normalizes -0.0');
  _expect(formatMathResult(0.5) == '0.5', 'keeps decimal fraction');
  _expect(formatMathResult(1.2500000000001) == '1.25', 'trims trailing zeros');
}

void _expectClose(double? actual, double expected, String label) {
  if (actual == null || (actual - expected).abs() > 1e-9) {
    stderr.writeln('FAILED: $label (got $actual, expected $expected)');
    exit(1);
  }
}

void _expect(bool condition, String message) {
  if (!condition) {
    stderr.writeln('FAILED: $message');
    exit(1);
  }
}
