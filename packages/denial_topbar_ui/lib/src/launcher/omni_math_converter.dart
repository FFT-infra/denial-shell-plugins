/// Pure-Dart inline math evaluator and offline-friendly natural-language unit
/// and currency converter for Omni Launcher / Spotlight.
///
/// Wraps [evaluateMathExpression] / [formatMathResult] from
/// `denial_services/calculator_eval.dart` and supports English and Chinese
/// length, mass, data, CSS, temperature, time, speed, area, and reference
/// currency conversions without network I/O.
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

enum _UnitKind {
  length,
  mass,
  data,
  css,
  temperature,
  time,
  speed,
  area,
  currency,
}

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
  '米': _UnitSpec(_UnitKind.length, 1.0, 'm'),
  'km': _UnitSpec(_UnitKind.length, 1000.0, 'km'),
  'kilometer': _UnitSpec(_UnitKind.length, 1000.0, 'km'),
  'kilometers': _UnitSpec(_UnitKind.length, 1000.0, 'km'),
  '公里': _UnitSpec(_UnitKind.length, 1000.0, 'km'),
  '千米': _UnitSpec(_UnitKind.length, 1000.0, 'km'),
  'cm': _UnitSpec(_UnitKind.length, 0.01, 'cm'),
  '厘米': _UnitSpec(_UnitKind.length, 0.01, 'cm'),
  'mm': _UnitSpec(_UnitKind.length, 0.001, 'mm'),
  '毫米': _UnitSpec(_UnitKind.length, 0.001, 'mm'),
  'mi': _UnitSpec(_UnitKind.length, 1609.344, 'mi'),
  'mile': _UnitSpec(_UnitKind.length, 1609.344, 'mi'),
  'miles': _UnitSpec(_UnitKind.length, 1609.344, 'mi'),
  '英里': _UnitSpec(_UnitKind.length, 1609.344, 'mi'),
  'yd': _UnitSpec(_UnitKind.length, 0.9144, 'yd'),
  '码': _UnitSpec(_UnitKind.length, 0.9144, 'yd'),
  'ft': _UnitSpec(_UnitKind.length, 0.3048, 'ft'),
  'feet': _UnitSpec(_UnitKind.length, 0.3048, 'ft'),
  'foot': _UnitSpec(_UnitKind.length, 0.3048, 'ft'),
  '英尺': _UnitSpec(_UnitKind.length, 0.3048, 'ft'),
  'in': _UnitSpec(_UnitKind.length, 0.0254, 'in'),
  'inch': _UnitSpec(_UnitKind.length, 0.0254, 'in'),
  'inches': _UnitSpec(_UnitKind.length, 0.0254, 'in'),
  '英寸': _UnitSpec(_UnitKind.length, 0.0254, 'in'),

  // Mass (base: kilogram)
  'kg': _UnitSpec(_UnitKind.mass, 1.0, 'kg'),
  '公斤': _UnitSpec(_UnitKind.mass, 1.0, 'kg'),
  '千克': _UnitSpec(_UnitKind.mass, 1.0, 'kg'),
  'jin': _UnitSpec(_UnitKind.mass, 0.5, '斤'),
  '斤': _UnitSpec(_UnitKind.mass, 0.5, '斤'),
  'g': _UnitSpec(_UnitKind.mass, 0.001, 'g'),
  '克': _UnitSpec(_UnitKind.mass, 0.001, 'g'),
  'mg': _UnitSpec(_UnitKind.mass, 1e-6, 'mg'),
  '毫克': _UnitSpec(_UnitKind.mass, 1e-6, 'mg'),
  't': _UnitSpec(_UnitKind.mass, 1000.0, 't'),
  'ton': _UnitSpec(_UnitKind.mass, 1000.0, 't'),
  '吨': _UnitSpec(_UnitKind.mass, 1000.0, 't'),
  'lb': _UnitSpec(_UnitKind.mass, 0.45359237, 'lb'),
  'lbs': _UnitSpec(_UnitKind.mass, 0.45359237, 'lb'),
  '磅': _UnitSpec(_UnitKind.mass, 0.45359237, 'lb'),
  'oz': _UnitSpec(_UnitKind.mass, 0.028349523125, 'oz'),
  '盎司': _UnitSpec(_UnitKind.mass, 0.028349523125, 'oz'),

  // Data size (base: byte)
  'b': _UnitSpec(_UnitKind.data, 1.0, 'B'),
  'byte': _UnitSpec(_UnitKind.data, 1.0, 'B'),
  'bytes': _UnitSpec(_UnitKind.data, 1.0, 'B'),
  '字节': _UnitSpec(_UnitKind.data, 1.0, 'B'),
  'kb': _UnitSpec(_UnitKind.data, 1000.0, 'KB'),
  'mb': _UnitSpec(_UnitKind.data, 1000000.0, 'MB'),
  'gb': _UnitSpec(_UnitKind.data, 1000000000.0, 'GB'),
  'tb': _UnitSpec(_UnitKind.data, 1000000000000.0, 'TB'),
  'kib': _UnitSpec(_UnitKind.data, 1024.0, 'KiB'),
  'mib': _UnitSpec(_UnitKind.data, 1048576.0, 'MiB'),
  'gib': _UnitSpec(_UnitKind.data, 1073741824.0, 'GiB'),
  'tib': _UnitSpec(_UnitKind.data, 1099511627776.0, 'TiB'),

  // Time (base: second)
  's': _UnitSpec(_UnitKind.time, 1.0, 's'),
  'sec': _UnitSpec(_UnitKind.time, 1.0, 's'),
  'secs': _UnitSpec(_UnitKind.time, 1.0, 's'),
  'second': _UnitSpec(_UnitKind.time, 1.0, 's'),
  'seconds': _UnitSpec(_UnitKind.time, 1.0, 's'),
  '秒': _UnitSpec(_UnitKind.time, 1.0, 's'),
  'ms': _UnitSpec(_UnitKind.time, 0.001, 'ms'),
  '毫秒': _UnitSpec(_UnitKind.time, 0.001, 'ms'),
  'min': _UnitSpec(_UnitKind.time, 60.0, 'min'),
  'mins': _UnitSpec(_UnitKind.time, 60.0, 'min'),
  'minute': _UnitSpec(_UnitKind.time, 60.0, 'min'),
  'minutes': _UnitSpec(_UnitKind.time, 60.0, 'min'),
  '分': _UnitSpec(_UnitKind.time, 60.0, 'min'),
  '分钟': _UnitSpec(_UnitKind.time, 60.0, 'min'),
  'h': _UnitSpec(_UnitKind.time, 3600.0, 'h'),
  'hr': _UnitSpec(_UnitKind.time, 3600.0, 'h'),
  'hrs': _UnitSpec(_UnitKind.time, 3600.0, 'h'),
  'hour': _UnitSpec(_UnitKind.time, 3600.0, 'h'),
  'hours': _UnitSpec(_UnitKind.time, 3600.0, 'h'),
  '小时': _UnitSpec(_UnitKind.time, 3600.0, 'h'),
  'd': _UnitSpec(_UnitKind.time, 86400.0, 'd'),
  'day': _UnitSpec(_UnitKind.time, 86400.0, 'd'),
  'days': _UnitSpec(_UnitKind.time, 86400.0, 'd'),
  '天': _UnitSpec(_UnitKind.time, 86400.0, 'd'),
  'wk': _UnitSpec(_UnitKind.time, 604800.0, 'wk'),
  'week': _UnitSpec(_UnitKind.time, 604800.0, 'wk'),
  'weeks': _UnitSpec(_UnitKind.time, 604800.0, 'wk'),
  '周': _UnitSpec(_UnitKind.time, 604800.0, 'wk'),

  // Speed (base: m/s)
  'mps': _UnitSpec(_UnitKind.speed, 1.0, 'm/s'),
  'm/s': _UnitSpec(_UnitKind.speed, 1.0, 'm/s'),
  '米每秒': _UnitSpec(_UnitKind.speed, 1.0, 'm/s'),
  'kmh': _UnitSpec(_UnitKind.speed, 1000.0 / 3600.0, 'km/h'),
  'kph': _UnitSpec(_UnitKind.speed, 1000.0 / 3600.0, 'km/h'),
  'km/h': _UnitSpec(_UnitKind.speed, 1000.0 / 3600.0, 'km/h'),
  '公里每小时': _UnitSpec(_UnitKind.speed, 1000.0 / 3600.0, 'km/h'),
  'mph': _UnitSpec(_UnitKind.speed, 1609.344 / 3600.0, 'mph'),
  '英里每小时': _UnitSpec(_UnitKind.speed, 1609.344 / 3600.0, 'mph'),
  'knot': _UnitSpec(_UnitKind.speed, 1852.0 / 3600.0, 'kn'),
  'knots': _UnitSpec(_UnitKind.speed, 1852.0 / 3600.0, 'kn'),

  // Area (base: square meter)
  'm2': _UnitSpec(_UnitKind.area, 1.0, 'm²'),
  'sqm': _UnitSpec(_UnitKind.area, 1.0, 'm²'),
  '平方米': _UnitSpec(_UnitKind.area, 1.0, 'm²'),
  '平米': _UnitSpec(_UnitKind.area, 1.0, 'm²'),
  'km2': _UnitSpec(_UnitKind.area, 1000000.0, 'km²'),
  '平方公里': _UnitSpec(_UnitKind.area, 1000000.0, 'km²'),
  'sqft': _UnitSpec(_UnitKind.area, 0.09290304, 'ft²'),
  'ft2': _UnitSpec(_UnitKind.area, 0.09290304, 'ft²'),
  '平方英尺': _UnitSpec(_UnitKind.area, 0.09290304, 'ft²'),
  'ha': _UnitSpec(_UnitKind.area, 10000.0, 'ha'),
  '公顷': _UnitSpec(_UnitKind.area, 10000.0, 'ha'),
  'mu': _UnitSpec(_UnitKind.area, 666.6666667, '亩'),
  '亩': _UnitSpec(_UnitKind.area, 666.6666667, '亩'),

  // CSS (base: px, 1rem = 16px)
  'px': _UnitSpec(_UnitKind.css, 1.0, 'px'),
  'rem': _UnitSpec(_UnitKind.css, 16.0, 'rem'),
  'em': _UnitSpec(_UnitKind.css, 16.0, 'em'),

  // Temperature (handled specially)
  'c': _UnitSpec(_UnitKind.temperature, 1.0, '°C'),
  'degc': _UnitSpec(_UnitKind.temperature, 1.0, '°C'),
  'celsius': _UnitSpec(_UnitKind.temperature, 1.0, '°C'),
  '摄氏度': _UnitSpec(_UnitKind.temperature, 1.0, '°C'),
  '度': _UnitSpec(_UnitKind.temperature, 1.0, '°C'),
  'f': _UnitSpec(_UnitKind.temperature, 1.0, '°F'),
  'degf': _UnitSpec(_UnitKind.temperature, 1.0, '°F'),
  'fahrenheit': _UnitSpec(_UnitKind.temperature, 1.0, '°F'),
  '华氏度': _UnitSpec(_UnitKind.temperature, 1.0, '°F'),
  'k': _UnitSpec(_UnitKind.temperature, 1.0, 'K'),
  'kelvin': _UnitSpec(_UnitKind.temperature, 1.0, 'K'),
  '开尔文': _UnitSpec(_UnitKind.temperature, 1.0, 'K'),

  // Offline reference currency rates (USD = 1.0 base)
  'usd': _UnitSpec(_UnitKind.currency, 1.0, 'USD'),
  '美元': _UnitSpec(_UnitKind.currency, 1.0, 'USD'),
  'eur': _UnitSpec(_UnitKind.currency, 1.085, 'EUR'),
  '欧元': _UnitSpec(_UnitKind.currency, 1.085, 'EUR'),
  'cny': _UnitSpec(_UnitKind.currency, 0.138, 'CNY'),
  'rmb': _UnitSpec(_UnitKind.currency, 0.138, 'CNY'),
  '人民币': _UnitSpec(_UnitKind.currency, 0.138, 'CNY'),
  '元': _UnitSpec(_UnitKind.currency, 0.138, 'CNY'),
  'jpy': _UnitSpec(_UnitKind.currency, 0.0066, 'JPY'),
  '日元': _UnitSpec(_UnitKind.currency, 0.0066, 'JPY'),
  'gbp': _UnitSpec(_UnitKind.currency, 1.27, 'GBP'),
  '英镑': _UnitSpec(_UnitKind.currency, 1.27, 'GBP'),
  'hkd': _UnitSpec(_UnitKind.currency, 0.128, 'HKD'),
  '港币': _UnitSpec(_UnitKind.currency, 0.128, 'HKD'),
  'twd': _UnitSpec(_UnitKind.currency, 0.031, 'TWD'),
  '台币': _UnitSpec(_UnitKind.currency, 0.031, 'TWD'),
  'krw': _UnitSpec(_UnitKind.currency, 0.00073, 'KRW'),
  '韩元': _UnitSpec(_UnitKind.currency, 0.00073, 'KRW'),
  'cad': _UnitSpec(_UnitKind.currency, 0.72, 'CAD'),
  'aud': _UnitSpec(_UnitKind.currency, 0.65, 'AUD'),
  'sgd': _UnitSpec(_UnitKind.currency, 0.745, 'SGD'),
  'chf': _UnitSpec(_UnitKind.currency, 1.13, 'CHF'),
};

final RegExp _conversionRe = RegExp(
  r'^\s*([+-]?(?:\d+(?:\.\d+)?|\.\d+)(?:[eE][+-]?\d+)?)\s*([a-zA-Z0-9°/\u4e00-\u9fff]+?)\s*(?:\s+(?:to|in|as)\s+|->|=>|换成|换算成|换算为|换算|等于多少|转为|转成|转|到)\s*([a-zA-Z0-9°/\u4e00-\u9fff]+)\s*$',
  caseSensitive: false,
);

final RegExp _mathTriggerRe = RegExp(
  r'[+\-*/%^()]|\b(?:sqrt|sin|cos|tan|abs|log|ln|pi)\b',
);

double? _convertTemperature(double value, String from, String to) {
  final f = from.replaceAll('°', '');
  final t = to.replaceAll('°', '');
  double celsius;
  if (f == 'c' || f == 'degc' || f == 'celsius' || f == '摄氏度' || f == '度') {
    celsius = value;
  } else if (f == 'f' || f == 'degf' || f == 'fahrenheit' || f == '华氏度') {
    celsius = (value - 32.0) * 5.0 / 9.0;
  } else if (f == 'k' || f == 'kelvin' || f == '开尔文') {
    celsius = value - 273.15;
  } else {
    return null;
  }
  if (t == 'c' || t == 'degc' || t == 'celsius' || t == '摄氏度' || t == '度') {
    return celsius;
  }
  if (t == 'f' || t == 'degf' || t == 'fahrenheit' || t == '华氏度') {
    return celsius * 9.0 / 5.0 + 32.0;
  }
  if (t == 'k' || t == 'kelvin' || t == '开尔文') {
    return celsius + 273.15;
  }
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
            ? '$formula (参考汇率)'
            : formula;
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
