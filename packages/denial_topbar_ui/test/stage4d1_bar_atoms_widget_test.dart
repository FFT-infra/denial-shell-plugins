import 'package:denial_module_engine/kit_module_runtime.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_topbar_ui/src/surface/shell_bar_status_atoms.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('live status atoms reflect ShellDataBus values and actions', (
    tester,
  ) async {
    final bus = ShellDataBus();
    bus.publish('network', const <String, Object?>{
      'wifi': <String, Object?>{
        'enabled': true,
        'connected': true,
        'ssid': 'StudioWiFi',
        'strength': 84,
      },
    });
    bus.publish('bluetooth', const <String, Object?>{
      'powered': true,
      'connectedCount': 2,
      'summary': 'AirPods, MX Master',
    });
    bus.publish('audio', const <String, Object?>{
      'available': true,
      'volume': 65,
      'muted': false,
    });
    bus.publish('keyboard', const <String, Object?>{
      'layout': 'us',
      'imActive': true,
      'imName': 'pinyin',
      'fcitxAvailable': true,
      'capsLock': true,
    });

    final dispatched = <String>[];
    var wifiTapped = false;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Row(
          children: <Widget>[
            Builder(
              builder: (ctx) => buildLiveWifiStatusAtom(
                ctx,
                options: const <String, Object?>{'showLabel': true},
                onTap: () => wifiTapped = true,
                bus: bus,
              ),
            ),
            Builder(
              builder: (ctx) => buildLiveBluetoothStatusAtom(
                ctx,
                options: const <String, Object?>{},
                onTap: () {},
                bus: bus,
              ),
            ),
            Builder(
              builder: (ctx) => buildLiveVolumeStatusAtom(
                ctx,
                options: const <String, Object?>{'showPercent': true},
                onTap: () {},
                dispatch: (e) => dispatched.add(e.id),
                bus: bus,
              ),
            ),
            Builder(
              builder: (ctx) => buildLiveKeyboardStatusAtom(
                ctx,
                options: const <String, Object?>{},
                dispatch: (e) => dispatched.add(e.id),
                bus: bus,
              ),
            ),
          ],
        ),
      ),
    );

    expect(find.text('StudioWiFi'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('65%'), findsOneWidget);
    expect(find.text('拼'), findsOneWidget);

    await tester.tap(find.text('StudioWiFi'));
    expect(wifiTapped, isTrue);

    await tester.tap(find.text('拼'));
    expect(dispatched.contains('keyboard.toggle_im'), isTrue);
  });

  testWidgets('bar.zone_layout lays out children honoring zone options', (
    tester,
  ) async {
    kitModAtoms.registerAll(<KitModAtomSpec>[
      KitModAtomSpec(
        id: 'bar.zone_layout',
        label: 'Zone Layout',
        zhLabel: '三区布局',
        icon: 'rectangle.split.3x1',
        builder: (ctx, {required host, required options, required compact}) =>
            buildZoneLayoutAtom(ctx, host: host, options: options),
      ),
    ]);

    const spec = KitModSpec(
      id: 'zone_test',
      name: 'Zone Test',
      root: KitModNode(
        id: 'z1',
        kind: KitModNodeKind.atom,
        atomId: 'bar.zone_layout',
        atomOptions: <String, Object?>{'spacing': 8},
        children: <KitModNode>[
          KitModNode(id: 'c_left', kind: KitModNodeKind.text, text: 'LEFT'),
          KitModNode(id: 'c_mid', kind: KitModNodeKind.text, text: 'CENTER'),
          KitModNode(id: 'c_right', kind: KitModNodeKind.text, text: 'RIGHT'),
        ],
      ),
    );

    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: SizedBox(
          width: 600,
          height: 36,
          child: KitModRenderer(spec: spec, host: KitModHost.bar),
        ),
      ),
    );
    expect(find.text('LEFT'), findsOneWidget);
    expect(find.text('CENTER'), findsOneWidget);
    expect(find.text('RIGHT'), findsOneWidget);
  });
}
