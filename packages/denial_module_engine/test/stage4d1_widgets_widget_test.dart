import 'dart:io';

import 'package:denial_module_engine/kit_module_runtime.dart';
import 'package:denial_module_engine/kit_module_schema.dart';
import 'package:denial_module_engine/mod_svg_painter.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('ui.dropZone renders child content in interactive and static modes', (
    tester,
  ) async {
    const spec = KitModSpec(
      id: 'drop_zone_test',
      name: 'Drop Zone Test',
      root: KitModNode(
        id: 'dz1',
        kind: KitModNodeKind.dropZone,
        children: <KitModNode>[
          KitModNode(id: 'lbl1', kind: KitModNodeKind.text, text: 'Drop Here'),
        ],
      ),
    );

    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: KitModRenderer(spec: spec, host: KitModHost.widget, interactive: false),
      ),
    );
    expect(find.text('Drop Here'), findsOneWidget);

    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: KitModRenderer(spec: spec, host: KitModHost.widget, interactive: true),
      ),
    );
    expect(find.text('Drop Here'), findsOneWidget);
  });

  testWidgets('KitModNodeKind.tabs injects extensionDashTabs when enabled', (
    tester,
  ) async {
    shellManifestRegistry.setExtensionDashTabs('ext_widget_test', const <KitModNode>[
      KitModNode(
        id: 'ext_tab_notes',
        kind: KitModNodeKind.column,
        text: 'Quick Notes',
        children: <KitModNode>[
          KitModNode(id: 'nt1', kind: KitModNodeKind.text, text: 'Body'),
        ],
      ),
    ]);
    addTearDown(() => shellManifestRegistry.removeExtensionSurfaces('ext_widget_test'));

    const spec = KitModSpec(
      id: 'tabs_test',
      name: 'Tabs Test',
      root: KitModNode(
        id: 'dms_tabs',
        kind: KitModNodeKind.tabs,
        atomOptions: <String, Object?>{'acceptExtensionDashTabs': true},
        children: <KitModNode>[
          KitModNode(id: 't1', kind: KitModNodeKind.text, text: 'Overview'),
        ],
      ),
    );

    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: KitModRenderer(spec: spec, host: KitModHost.controlCenter),
      ),
    );
    expect(find.text('Overview'), findsOneWidget);
    expect(find.text('Quick Notes'), findsOneWidget);
  });

  testWidgets('KitModSvgView renders file:// SVG with inherited stroke', (
    tester,
  ) async {
    final tmp = Directory.systemTemp.createTempSync('denial_svg_wt_');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final file = File('${tmp.path}/arc icon.svg')
      ..writeAsStringSync(
        '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">'
        '<g><path d="M4 12 A 8 8 0 0 1 20 12"/></g></svg>',
      );
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: KitModSvgView(
          source: file.uri.toString(),
          color: const Color(0xffffffff),
          width: 24,
          height: 24,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(CustomPaint), findsOneWidget);
  });
}
