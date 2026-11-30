import 'package:denial_shell_kit/kit_panel_style.dart';
import 'package:denial_shell_kit/kit_widgets.dart';

void _expect(bool condition, String label) {
  if (!condition) throw StateError('FAIL: $label');
}

void main() {
  // Panel & widget style parsing.
  for (final style in KitPanelStyle.values) {
    _expect(
      KitPanelStyle.tryParse(style.name) == style,
      'KitPanelStyle round-trip ${style.name}',
    );
  }
  _expect(KitPanelStyle.tryParse('bogus') == null, 'invalid panel style');
  _expect(
    KitWidgetStyle.tryParse('glass') == KitWidgetStyle.glass &&
        KitWidgetStyle.tryParse('color') == KitWidgetStyle.color,
    'KitWidgetStyle round-trip',
  );

  // Registry builtins cover core macOS and extended desktop widgets.
  final reg = KitWidgetRegistry();
  for (final id in <String>[
    'calendar',
    'clock',
    'worldclock',
    'weather',
    'battery',
    'cpu',
    'storage',
    'network',
    'media',
    'audio',
    'timer',
    'pomodoro',
    'reminders',
    'notes',
    'quickactions',
    'shortcuts',
    'wallpaper',
    'launcher',
    'calculator',
    'colorpicker',
    'updates',
    'processes',
    'sysinfo',
    'stopwatch',
    'wifi',
    'bluetooth',
    'todo',
    'countdown',
    'vpn',
    'tally',
    'batteries',
  ]) {
    final spec = reg.byId(id);
    _expect(spec != null, 'builtin widget $id registered');
    _expect(
      spec!.iconName != null && spec.iconName!.isNotEmpty,
      'builtin widget $id has iconName',
    );
  }

  // Size clamping & cycling.
  final calc = reg.byId('calculator')!;
  _expect(
    calc.iconName == 'calculate' &&
        calc.resolveOptions()['showHistory'] == true &&
        calc.resolveOptions(<String, Object?>{'showHistory': false})['showHistory'] ==
            false,
    'calculator options schema resolves',
  );
  _expect(
    reg.byId('processes')!.resolveOptions(<String, Object?>{
          'sortBy': 'memory',
          'maxRows': 99,
        })['maxRows'] ==
        12,
    'processes maxRows clamped via optionsSchema',
  );
  _expect(
    reg.byId('colorpicker')!.resolveOptions()['defaultFormat'] == 'hex',
    'colorpicker defaultFormat resolves',
  );

  final cal = reg.byId('calendar')!;
  _expect(cal.supportedSizes.length == 3, 'calendar supports S/M/L');
  _expect(cal.hasOptions, 'calendar exposes optionsSchema');
  _expect(
    cal.resolveOptions(<String, Object?>{'mondayFirst': false})['mondayFirst'] ==
        false,
    'calendar option override resolves',
  );
  _expect(
    cal.nextSize(KitWidgetSize.small) == KitWidgetSize.medium,
    'S -> M cycle',
  );
  _expect(
    cal.nextSize(KitWidgetSize.medium) == KitWidgetSize.large,
    'M -> L cycle',
  );
  _expect(
    cal.nextSize(KitWidgetSize.large) == KitWidgetSize.small,
    'L -> S cycle',
  );

  // Magnetic corner resize snapping.
  final snapMedium = snapWidgetResize(
    current: KitWidgetSize.small,
    supported: cal.supportedSizes,
    dx: 100,
    dy: 10,
    cell: 164,
    gap: 12,
  );
  _expect(snapMedium == KitWidgetSize.medium, 'drag right snaps S -> M');

  final snapLarge = snapWidgetResize(
    current: KitWidgetSize.small,
    supported: cal.supportedSizes,
    dx: 110,
    dy: 110,
    cell: 164,
    gap: 12,
  );
  _expect(snapLarge == KitWidgetSize.large, 'drag down-right snaps S -> L');

  final snapBackSmall = snapWidgetResize(
    current: KitWidgetSize.large,
    supported: cal.supportedSizes,
    dx: -140,
    dy: -140,
    cell: 164,
    gap: 12,
  );
  _expect(snapBackSmall == KitWidgetSize.small, 'drag up-left snaps L -> S');

  // Custom widget registration & JSON round-trip (including extended fields).
  final id = reg.freshCustomId('Disk Usage');
  _expect(id == 'custom.disk_usage', 'freshCustomId slug');
  final def = KitCustomWidgetDef(
    id: id,
    title: 'Disk Usage',
    kind: KitCustomWidgetKind.command,
    iconName: 'internaldrive',
    command: 'df -h / | tail -1',
    refreshSeconds: 60,
    format: KitCustomWidgetFormat.gauge,
    showHeader: false,
    unit: '%',
    maxValue: 100,
  );
  reg.registerCustom(def);
  _expect(reg.byId(id)?.isCustom == true, 'custom widget registered');
  _expect(
    reg.byId(id)?.iconName == 'internaldrive',
    'custom widget propagates iconName to KitWidgetSpec',
  );
  final exported = reg.exportCustomJson();
  final reg2 = KitWidgetRegistry()..loadCustomJson(exported);
  final restored = reg2.byId(id);
  _expect(
    restored != null &&
        restored.custom!.command == 'df -h / | tail -1' &&
        restored.custom!.refreshSeconds == 60 &&
        restored.custom!.iconName == 'internaldrive' &&
        restored.custom!.format == KitCustomWidgetFormat.gauge &&
        restored.custom!.showHeader == false &&
        restored.custom!.unit == '%' &&
        restored.custom!.maxValue == 100,
    'custom widget extended JSON round-trip',
  );
  reg2.removeCustom(id);
  _expect(reg2.byId(id) == null, 'custom widget removed');

  // Third-party widget registration with defaultOptions + optionsSchema.
  reg.register(
    const KitWidgetSpec(
      id: 'plugin.stocks',
      title: 'Stocks',
      category: KitWidgetCategory.productivity,
      iconName: 'chart.line.uptrend.xyaxis',
      supportedSizes: <KitWidgetSize>[KitWidgetSize.medium],
      defaultSize: KitWidgetSize.medium,
      defaultOptions: <String, Object?>{'symbol': 'AAPL'},
      optionsSchema: <KitPartOption>[
        KitPartOption.text(key: 'symbol', label: 'Ticker', defaultValue: 'SPY'),
      ],
    ),
  );
  final stocks = reg.byId('plugin.stocks');
  _expect(
    stocks != null &&
        stocks.resolveOptions()['symbol'] == 'AAPL' &&
        stocks.resolveOptions(<String, Object?>{'symbol': 'NVDA'})['symbol'] ==
            'NVDA',
    'third-party widget spec options resolve',
  );
  reg.unregister('plugin.stocks');
  _expect(reg.byId('plugin.stocks') == null, 'third-party widget unregistered');
}
