import 'package:denial_module_engine/kit_options.dart';

void _expect(bool condition, String label) {
  if (!condition) throw StateError('FAIL: $label');
}

void main() {
  const schema = <KitPartOption>[
    KitPartOption.toggle(
      key: 'showSeconds',
      label: 'Show seconds',
      defaultValue: false,
    ),
    KitPartOption.intRange(
      key: 'maxWidth',
      label: 'Max width',
      defaultValue: 220,
      min: 80,
      max: 500,
      step: 10,
      unit: 'px',
    ),
    KitPartOption.doubleRange(
      key: 'scrollStep',
      label: 'Scroll step',
      defaultValue: 0.05,
      min: 0.01,
      max: 0.2,
      step: 0.01,
    ),
    KitPartOption.choice(
      key: 'style',
      label: 'Style',
      defaultValue: 'dots',
      choices: <KitOptionChoice>[
        KitOptionChoice(value: 'dots', label: 'Dots'),
        KitOptionChoice(value: 'numbers', label: 'Numbers'),
        KitOptionChoice(value: 'roman', label: 'Roman'),
      ],
    ),
    KitPartOption.multiChoice(
      key: 'metrics',
      label: 'Metrics',
      defaultValue: <String>['cpu', 'ram'],
      choices: <KitOptionChoice>[
        KitOptionChoice(value: 'cpu', label: 'CPU'),
        KitOptionChoice(value: 'ram', label: 'RAM'),
        KitOptionChoice(value: 'temp', label: 'Temp'),
      ],
    ),
    KitPartOption.text(
      key: 'format',
      label: 'Format',
      defaultValue: 'HH:mm',
      maxLength: 16,
    ),
  ];

  // Defaults resolved cleanly from schema + defaultOptions.
  final defaults = resolveKitOptions(schema, const <String, Object?>{
    'maxWidth': 240,
  });
  _expect(defaults['showSeconds'] == false, 'toggle default');
  _expect(defaults['maxWidth'] == 240, 'defaultOptions override schema');
  _expect(defaults['scrollStep'] == 0.05, 'doubleRange default');
  _expect(defaults['style'] == 'dots', 'choice default');
  _expect(
    (defaults['metrics'] as List<String>).join(',') == 'cpu,ram',
    'multiChoice default',
  );
  _expect(defaults['format'] == 'HH:mm', 'text default');

  // Overrides are sanitized, clamped, and invalid values fall back safely.
  final resolved = resolveKitOptions(
    schema,
    const <String, Object?>{},
    <String, Object?>{
      'showSeconds': 'yes',
      'maxWidth': 9999,
      'scrollStep': -2.0,
      'style': 'invalid_style',
      'metrics': <Object?>['temp', 'bogus', 'cpu', 'temp', 42],
      'format': '12345678901234567890',
      'extraKey': 'kept',
    },
  );
  _expect(resolved['showSeconds'] == false, 'non-bool falls back');
  _expect(resolved['maxWidth'] == 500, 'intRange clamped to max');
  _expect(resolved['scrollStep'] == 0.01, 'doubleRange clamped to min');
  _expect(resolved['style'] == 'dots', 'invalid choice falls back');
  _expect(
    (resolved['metrics'] as List<String>).join(',') == 'temp,cpu',
    'multiChoice deduplicated & filtered',
  );
  _expect(
    (resolved['format'] as String).length == 16,
    'text truncated to maxLength',
  );
  _expect(resolved['extraKey'] == 'kept', 'unknown keys preserved');
}
