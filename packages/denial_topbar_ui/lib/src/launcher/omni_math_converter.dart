/// Pure-Dart inline math evaluator and offline-friendly unit + currency
/// converter for Omni Launcher.
///
/// Wraps [evaluateMathExpression] / [formatMathResult] from
/// `denial_services/calculator_eval.dart` and adds CSS/data/length/mass/
/// temperature and reference currency conversions without network I/O.
library;

import 'package:denial_services/calculator_eval.dart';

/// Result of evaluating a math expression or unit/currency conversion query.
class OmniCalcEvaluation {
  const OmniCalcEvaluation({
    required this.query,
    required this.resultText,
    required this.formula,
    required this.breakdown,
    this.isConversion = false,
    this.isReferenceRate = false,
  });

  final String query;
  final String resultText;
  final String formula;
  final String breakdown;
  final bool isConversion;
  final bool isReferenceRate;
}

enum _UnitKind { length, mass, data, css, temperature, currency }

class _UnitSpec {
  const _UnitSpec(this.kind, this.factor, this.label);
  final _UnitKind kind;
  final double factor;
  final String label;
}

const Map<String, _UnitSpec> _kUnits = <String, _UnitSpec>{
  // Length (base: meter)
  'm': _UnitSpec(_UnitKind.length, 1.0, 'm'),
  'meter': _UnitSpec(_UnitKind.length, 1.0, 'm'),
  'meters': _UnitSpec(_UnitKind.length, 1.0, 'm'),
  'km': _UnitSpec(_UnitKind.length, 1000.0, 'km'),
  'cm': _UnitSpec(_UnitKind.length, 0.01, 'cm'),
  'mm': _UnitSpec(_UnitKind.length, 0.001, 'mm'),
  'mi': _UnitSpec(_UnitKind.length, 1609.344, 'mi'),
  'mile': _UnitSpec(_UnitKind.length, 1609.344, 'mi'),
  'miles': _UnitSpec(_UnitKind.length, 1609.344, 'mi'),
  'yd': _UnitSpec(_UnitKind.length, 0.9144, 'yd'),
  'ft': _UnitSpec(_UnitKind.length, 0.3048, 'ft'),
  'in': _UnitSpec(_UnitKind.length, 0.0254, 'in'),
  'inch': _UnitSpec(_UnitKind.length, 0.0254, 'in'),

  // Mass (base: kilogram)
  'kg': _UnitSpec(_UnitKind.mass, 1.0, 'kg'),
  'g': _UnitSpec(_UnitKind.mass, 0.001, 'g'),
  'mg': _UnitSpec(_UnitKind.mass, 1e-6, 'mg'),
  'lb': _UnitSpec(_UnitKind.mass, 0.45359237, 'lb'),
  'lbs': _UnitSpec(_UnitKind.mass, 0.45359237, 'lb'),
  'oz': _UnitSpec(_UnitKind.mass, 0.028349523125, 'oz'),

  // Data size (base: byte)
  'b': _UnitSpec(_UnitKind.data, 1.0, 'B'),
  'byte': _UnitSpec(_UnitKind.data, 1.0, 'B'),
  'bytes': _UnitSpec(_UnitKind.data, 1.0, 'B'),
  'kb': _UnitSpec(_UnitKind.data, 1000.0, 'KB'),
  'mb': _UnitSpec(_UnitKind.data, 1000000.0, 'MB'),
  'gb': _UnitSpec(_UnitKind.data, 1000000000.0, 'GB'),
  'tb': _UnitSpec(_UnitKind.data, 1000000000000.0, 'TB'),
  'kib': _UnitSpec(_UnitKind.data, 1024.0, 'KiB'),
  'mib': _UnitSpec(_UnitKind.data, 1048576.0, 'MiB'),
  'gib': _UnitSpec(_UnitKind.data, 1073741824.0, 'GiB'),
  'tib': _UnitSpec(_UnitKind.data, 1099511627776.0, 'TiB'),

  // CSS (base: px, 1rem = 16px)
  'px': _UnitSpec(_UnitKind.css, 1.0, 'px'),
  'rem': _UnitSpec(_UnitKind.css, 16.0, 'rem'),
  'em': _UnitSpec(_UnitKind.css, 16.0, 'em'),

  // Temperature (handled specially)
  'c': _UnitSpec(_UnitKind.temperature, 1.0, '°C'),
  'degc': _UnitSpec(_UnitKind.temperature, 1.0, '°C'),
  'celsius': _UnitSpec(_UnitKind.temperature, 1.0, '°C'),
  'f': _UnitSpec(_UnitKind.temperature, 1.0, '°F'),
  'degf': _UnitSpec(_UnitKind.temperature, 1.0, '°F'),
  'fahrenheit': _UnitSpec(_UnitKind.temperature, 1.0, '°F'),
  'k': _UnitSpec(_UnitKind.temperature, 1.0, 'K'),
  'kelvin': _UnitSpec(_UnitKind.temperature, 1.0, 'K'),

  // Offline reference currency rates (USD = 1.0 base)
  'usd': _UnitSpec(_UnitKind.currency, 1.0, 'USD'),
  'eur': _UnitSpec(_UnitKind.currency, 1.085, 'EUR'),
  'cny': _UnitSpec(_UnitKind.currency, 0.138, 'CNY'),
  'rmb': _UnitSpec(_UnitKind.currency, 0.138, 'CNY'),
  'jpy': _UnitSpec(_UnitKind.currency, 0.0066, 'JPY'),
  'gbp': _UnitSpec(_UnitKind.currency, 1.27, 'GBP'),
  'hkd': _UnitSpec(_UnitKind.currency, 0.128, 'HKD'),
  'twd': _UnitSpec(_UnitKind.currency, 0.031, 'TWD'),
  'krw': _UnitSpec(_UnitKind.currency, 0.00073, 'KRW'),
  'cad': _UnitSpec(_UnitKind.currency, 0.72, 'CAD'),
  'aud': _UnitSpec(_UnitKind.currency, 0.65, 'AUD'),
  'sgd': _UnitSpec(_UnitKind.currency, 0.745, 'SGD'),
  'chf': _UnitSpec(_UnitKind.currency, 1.13, 'CHF'),
};

final RegExp _conversionRe = RegExp(
  r'^\s*([+-]?(?:\d+(?:\.\d+)?|\.\d+)(?:[eE][+-]?\d+)?)\s*([a-zA-Z°]+)\s+(?:to|in|->|=>|as)\s+([a-zA-Z°]+)\s*$',
);

final RegExp _mathTriggerRe = RegExp(r'[+\-*/%^()]|\b(?:sqrt|sin|cos|tan|abs|log|ln|pi)\b');

double? _convertTemperature(double value, String from, String to) {
  final f = from.replaceAll('°', '');
  final t = to.replaceAll('°', '');
  double celsius;
  if (f == 'c' || f == 'degc' || f == 'celsius') {
    celsius = value;
  } else if (f == 'f' || f == 'degf' || f == 'fahrenheit') {
    celsius = (value - 32.0) * 5.0 / 9.0;
  } else if (f == 'k' || f == 'kelvin') {
    celsius = value - 273.15;
  } else {
    return null;
  }
  if (t == 'c' || t == 'degc' || t == 'celsius') return celsius;
  if (t == 'f' || t == 'degf' || t == 'fahrenheit') {
    return celsius * 9.0 / 5.0 + 32.0;
  }
  if (t == 'k' || t == 'kelvin') return celsius + 273.15;
  return null;
}

/// Evaluates [rawQuery] as either a unit/currency conversion or an inline math
/// expression. Returns `null` when [rawQuery] is not a valid calculation.
OmniCalcEvaluation? evaluateOmniMathOrUnit(
  String rawQuery, {
  bool allowPlainNumber = false,
}) {
  var q = rawQuery.trim();
  if (q.startsWith('=')) q = q.substring(1).trim();
  if (q.isEmpty) return null;

  final convMatch = _conversionRe.firstMatch(q);
  if (convMatch != null) {
    final amount = double.tryParse(convMatch.group(1)!);
    final rawFrom = convMatch.group(2)!.toLowerCase().replaceAll('°', '');
    final rawTo = convMatch.group(3)!.toLowerCase().replaceAll('°', '');
    final fromSpec = _kUnits[rawFrom];
    final toSpec = _kUnits[rawTo];
    if (amount != null &&
        amount.isFinite &&
        fromSpec != null &&
        toSpec != null &&
        fromSpec.kind == toSpec.kind) {
      double? converted;
      if (fromSpec.kind == _UnitKind.temperature) {
        converted = _convertTemperature(amount, rawFrom, rawTo);
      } else {
        converted = amount * fromSpec.factor / toSpec.factor;
      }
      if (converted != null && converted.isFinite) {
        final formattedAmount = formatMathResult(amount);
        final formattedOut = fromSpec.kind == _UnitKind.currency
            ? converted.toStringAsFixed(2)
            : formatMathResult(converted);
        final resultText = '$formattedOut ${toSpec.label}';
        final formula = '$formattedAmount ${fromSpec.label} = $resultText';
        final note = fromSpec.kind == _UnitKind.currency
            ? 'Offline reference exchange rate'
            : fromSpec.kind == _UnitKind.css
            ? '1 rem = 16 px'
            : 'Exact ${fromSpec.kind.name} conversion';
        return OmniCalcEvaluation(
          query: q,
          resultText: resultText,
          formula: formula,
          breakdown: note,
          isConversion: true,
          isReferenceRate: fromSpec.kind == _UnitKind.currency,
        );
      }
    }
  }

  if (!allowPlainNumber && !_mathTriggerRe.hasMatch(q)) {
    return null;
  }
  final val = evaluateMathExpression(q);
  if (val == null || !val.isFinite) return null;
  final formatted = formatMathResult(val);
  if (formatted.isEmpty) return null;
  return OmniCalcEvaluation(
    query: q,
    resultText: formatted,
    formula: '$q = $formatted',
    breakdown: 'Math evaluation',
  );
}
