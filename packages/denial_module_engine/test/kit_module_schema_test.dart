import 'package:denial_module_engine/kit_module_schema.dart';

void _expect(bool condition, String message) {
  if (!condition) throw StateError('kit_module_schema_test failed: $message');
}

void main() {
  kitModules.persistToStore = false;
  kitModules.loadJson(null, persist: false);

  // 1. All 13 blueprints survive JSON export/import round-trip.
  _expect(KitModBlueprints.all.length == 13, 'expected 13 blueprints');
  for (final bp in KitModBlueprints.all) {
    final encoded = bp.exportJsonString();
    final imported = KitModSpec.importJsonString(encoded);
    _expect(
      imported.error == null && imported.spec != null,
      '${bp.id} import error: ${imported.error}',
    );
    _expect(imported.spec!.id == bp.id, '${bp.id} id preserved');
    _expect(imported.spec!.name == bp.name, '${bp.id} name preserved');
    _expect(
      imported.spec!.hosts.length == bp.hosts.length,
      '${bp.id} hosts preserved',
    );
    _expect(
      imported.spec!.variants.length == bp.variants.length,
      '${bp.id} variants preserved',
    );
  }

  // 2. Invalid JSON reports friendly error.
  final badJson = KitModSpec.importJsonString('{not json');
  _expect(
    badJson.spec == null && badJson.error != null,
    'rejects malformed JSON',
  );

  // 3. Template / pipes / number / bool / series evaluators.
  final rendered = evalKitModTemplate(
    'CPU {{system.cpu}}% · {{media.title | upper}} · {{wifi.missing | default:Offline}} · Count {{state.count}}',
    kitModSampleContext,
  );
  _expect(
    rendered == 'CPU 28% · MIDNIGHT CITY · Offline · Count 3',
    'template interpolation + pipes: $rendered',
  );
  _expect(
    evalKitModNumber('{{battery.percent}}', kitModSampleContext) == 76,
    'number eval parses binding',
  );
  _expect(
    evalKitModBool('system.cpu >= 28', kitModSampleContext) &&
        evalKitModBool('system.cpu <= 28', kitModSampleContext) &&
        evalKitModBool('media.title != None', kitModSampleContext),
    'comparison >=, <=, != evaluate true',
  );
  _expect(
    !evalKitModBool('!state.active', kitModSampleContext),
    'negated bool evaluates false',
  );
  final series = evalKitModSeries('{{system.cpuHistory}}', kitModSampleContext);
  _expect(
    series.length == 10 && series.first == 18,
    'series eval extracts list',
  );

  // 3b. Native atom, scroll action, listen mode, and multi-host variant round-trip.
  final multi = KitModBlueprints.mediaMultiSurface;
  _expect(
    multi.rootFor(KitModHost.bar).id == 'bar_root' &&
        multi.rootFor(KitModHost.widget).kind == KitModNodeKind.atom &&
        multi.rootFor(KitModHost.widget).atomId == 'media.player' &&
        multi.rootFor(KitModHost.bar).onScrollUp?.target == 'media.prev',
    'rootFor resolves host variant and scroll actions',
  );
  final restoredMulti = KitModSpec.fromJson(multi.toJson())!;
  _expect(
    restoredMulti.rootFor(KitModHost.bar).onScrollDown?.target ==
            'media.next' &&
        restoredMulti.withVariant(KitModHost.bar, null).variants.isEmpty,
    'variants & withVariant work cleanly',
  );
  final listenDs = KitModDataSource.fromJson(<String, Object?>{
    'id': 'stream',
    'kind': 'shell',
    'command': 'pactl subscribe',
    'mode': 'listen',
  })!;
  _expect(
    listenDs.mode == 'listen' && listenDs.toJson()['mode'] == 'listen',
    'listen data source mode round-trips',
  );

  // 4. Immutable tree edits (findById / insertChild / replaceById / removeById).
  final root = KitModBlueprints.batteryRing.root;
  _expect(
    root.findById('ring')?.kind == KitModNodeKind.ring,
    'findById locates ring',
  );
  final withChild = root.insertChild(
    'root',
    const KitModNode(
      id: 'extra',
      kind: KitModNodeKind.text,
      text: 'Health 99%',
    ),
  );
  _expect(
    withChild.findById('extra')?.text == 'Health 99%',
    'insertChild adds child',
  );
  final edited = withChild.replaceById(
    'extra',
    (n) => n.copyWith(text: 'Health 100%'),
  );
  _expect(
    edited.findById('extra')?.text == 'Health 100%',
    'replaceById updates child',
  );
  final removed = edited.removeById('extra');
  _expect(removed.findById('extra') == null, 'removeById deletes child');

  // 5. Registry state & CRUD.
  final id = kitModules.freshId('Test Counter');
  _expect(id.startsWith('mod.test_counter'), 'freshId formats slug: $id');
  final custom = KitModBlueprints.quickCounter.copyWith(id: id, name: 'Test');
  kitModules.upsert(custom);
  _expect(kitModules.byId(id) != null, 'upsert stores module');
  kitModules.incrementStateKey(custom, 'count', 5);
  _expect(
    kitModules.stateFor(custom)['count'] == 5,
    'incrementStateKey updates state',
  );
  kitModules.toggleStateKey(custom, 'active');
  _expect(
    kitModules.stateFor(custom)['active'] == true,
    'toggleStateKey toggles bool',
  );
  kitModules.remove(id);
  _expect(kitModules.byId(id) == null, 'remove deletes module');

  // 6. Lossless V1 -> V2 legacy migration & idempotency.
  final migratedBar = KitModLegacyMigrator.fromBarModuleJson(<String, Object?>{
    'id': 'gpu_temp',
    'label': 'GPU',
    'command': 'echo 55C',
    'intervalSeconds': 10,
    'format': 'plain',
    'iconName': 'flame.fill',
    'onClickCommand': 'notify-send gpu',
  });
  _expect(
    migratedBar != null &&
        migratedBar.id == 'mod.bar_gpu_temp' &&
        migratedBar.hosts.contains(KitModHost.bar) &&
        migratedBar.dataSources.length == 1 &&
        migratedBar.root.onTap?.target == 'notify-send gpu',
    'legacy V1 bar module migrates losslessly to V2 KitModSpec',
  );
  final migratedTile = KitModLegacyMigrator.fromCcTileJson(<String, Object?>{
    'id': 'vpn_quick',
    'title': 'VPN',
    'subtitle': 'WireGuard',
    'command': 'wg-quick up wg0',
    'isToggle': true,
    'defaultSize': 's2x1',
  });
  _expect(
    migratedTile != null &&
        migratedTile.id == 'mod.tile_vpn_quick' &&
        migratedTile.hosts.contains(KitModHost.controlCenter) &&
        migratedTile.root.onTap?.target == 'wg-quick up wg0',
    'legacy V1 CC tile migrates losslessly to V2 KitModSpec',
  );
  final migratedWidget = KitModLegacyMigrator.fromWidgetJson(<String, Object?>{
    'id': 'disk_ring',
    'title': 'Disk',
    'kind': 'command',
    'command': 'echo {"percentage":68}',
    'format': 'ring',
    'defaultSize': 'small',
  });
  _expect(
    migratedWidget != null &&
        migratedWidget.id == 'mod.widget_disk_ring' &&
        migratedWidget.hosts.contains(KitModHost.widget) &&
        migratedWidget.root.findById('body')?.kind == KitModNodeKind.ring,
    'legacy V1 custom widget migrates losslessly to V2 KitModSpec',
  );
  final firstRun = kitModules.migrateLegacy(
    barModules: <Object?>[
      <String, Object?>{
        'id': 'gpu_temp',
        'label': 'GPU',
        'command': 'echo 55C',
      },
    ],
    ccTiles: <Object?>[
      <String, Object?>{'id': 'vpn_quick', 'title': 'VPN', 'command': 'wg'},
    ],
    customWidgets: <Object?>[
      <String, Object?>{
        'id': 'disk_ring',
        'title': 'Disk',
        'kind': 'note',
        'noteText': 'OK',
      },
    ],
    persist: false,
  );
  _expect(firstRun == 3, 'migrateLegacy imports all 3 legacy items');
  final secondRun = kitModules.migrateLegacy(
    barModules: <Object?>[
      <String, Object?>{
        'id': 'gpu_temp',
        'label': 'GPU',
        'command': 'echo 55C',
      },
    ],
    persist: false,
  );
  _expect(secondRun == 0, 'migrateLegacy is idempotent on repeated calls');
  kitModules.remove('mod.bar_gpu_temp');
  kitModules.remove('mod.tile_vpn_quick');
  kitModules.remove('mod.widget_disk_ring');

  // 7. Pure-Dart shell output parser & legacy quick action migration.
  final waybarParsed = parseKitShellOutput(
    '{"text":"55C","tooltip":"GPU temp","class":["warm"],"percentage":72}',
    'waybarJson',
  );
  _expect(
    waybarParsed.text == '55C' &&
        waybarParsed.tooltip == 'GPU temp' &&
        waybarParsed.cssClass == 'warm' &&
        waybarParsed.percentage == 72,
    'parseKitShellOutput parses Waybar JSON',
  );
  final plainParsed = parseKitShellOutput('Line 1\nLine 2\nLine 3', 'plain');
  _expect(
    plainParsed.text == 'Line 1' && plainParsed.tooltip == 'Line 2\nLine 3',
    'parseKitShellOutput parses plain multi-line output',
  );
  final qaSpec = KitModLegacyMigrator.fromQuickActionJson(<String, Object?>{
    'id': 'qa_term',
    'label': 'Terminal',
    'iconName': 'terminal',
    'command': 'foot',
  });
  _expect(
    qaSpec != null &&
        qaSpec.id == 'mod.action_qa_term' &&
        qaSpec.root.onTap?.target == 'foot',
    'fromQuickActionJson migrates legacy quick action',
  );

  // 8. Native declarative primitives (expandable, tabs, input) roundtrip.
  final interactiveNode = KitModNode(
    id: 'panel_tabs',
    kind: KitModNodeKind.tabs,
    children: const <KitModNode>[
      KitModNode(
        id: 'tab_wifi',
        kind: KitModNodeKind.expandable,
        text: 'Wi-Fi',
        icon: 'wifi',
        children: <KitModNode>[
          KitModNode(
            id: 'wifi_filter',
            kind: KitModNodeKind.input,
            text: 'Filter networks...',
            valueExpr: 'wifiFilter',
          ),
        ],
      ),
    ],
  );
  final roundtripped = KitModNode.fromJson(interactiveNode.toJson());
  _expect(
    roundtripped.kind == KitModNodeKind.tabs &&
        roundtripped.kind.isContainer &&
        roundtripped.children.first.kind == KitModNodeKind.expandable &&
        roundtripped.children.first.kind.isContainer &&
        roundtripped.children.first.children.first.kind ==
            KitModNodeKind.input &&
        !roundtripped.children.first.children.first.kind.isContainer,
    'expandable, tabs, and input node kinds serialize and parse cleanly',
  );

  // 9. Static ShellDataBus topic extraction (Zero-Idle), v1 ShellActionEnvelope
  //    actions, extra gestures, and logical boolean/default-path expressions.
  const pureAtomTree = KitModNode(
    id: 'atom_only',
    kind: KitModNodeKind.atom,
    atomId: 'weather.summary',
  );
  _expect(
    extractKitModTopics(pureAtomTree).isEmpty,
    'pure atom node without expressions produces empty bus topic demand',
  );

  final v1Tree = KitModNode.fromJson(<String, Object?>{
    'id': 'desk_root',
    'kind': 'column',
    'bgRole': 'surfaceContainerHigh',
    'visibleWhen': 'audio.muted || audio.volume != 100',
    'onTap': <String, Object?>{
      'id': 'surface.push_subpage',
      'params': <String, Object?>{'surfaceId': 'panel.dash', 'subpageId': 'wifi'},
    },
    'onMiddleTap': <String, Object?>{'id': 'media.play_pause'},
    'onDoubleTap': <String, Object?>{'id': 'audio.toggle_mute'},
    'onLongPress': <String, Object?>{
      'id': 'dialog.open',
      'params': <String, Object?>{'kind': 'settings'},
    },
    'children': <Object?>[
      <String, Object?>{
        'id': 't_sys',
        'kind': 'text',
        'text': '{{system.cpu}}% {{wifi.ssid}} {{lyrics.current | default:media.artist}}',
      },
      <String, Object?>{
        'id': 't_ws',
        'kind': 'text',
        'text': '{{outputs.DP-1.workspaces.active}} {{time.hhmmss}}',
      },
      <String, Object?>{
        'id': 't_spec',
        'kind': 'chart',
        'seriesExpr': 'media.spectrum',
      },
    ],
  });
  final demand = extractKitModTopics(v1Tree);
  _expect(
    demand.needsSeconds &&
        demand.topics.containsAll(<String>{
          'audio',
          'telemetry',
          'network',
          'lyrics',
          'media',
          'media.spectrum',
          'outputs',
          'workspaces',
          'time',
          'palette',
        }),
    'extractKitModTopics discovers all normalized topics, HCT palette, spectrum & seconds: ${demand.topics}',
  );

  final v1Roundtrip = KitModNode.fromJson(v1Tree.toJson());
  _expect(
    v1Roundtrip.onTap?.envelope?.id == 'surface.push_subpage' &&
        v1Roundtrip.onTap?.envelope?.stringParam('subpageId') == 'wifi' &&
        v1Roundtrip.onMiddleTap?.envelope?.id == 'media.play_pause' &&
        v1Roundtrip.onDoubleTap?.envelope?.id == 'audio.toggle_mute' &&
        v1Roundtrip.onLongPress?.envelope?.stringParam('kind') == 'settings',
    'v1 ShellActionEnvelope actions and middle/double/long gestures round-trip',
  );

  // Dotted default fallback & logical operators.
  final fallbackCtx = <String, Object?>{
    'lyrics': <String, Object?>{'current': ''},
    'media': <String, Object?>{'artist': 'M83'},
    'audio': <String, Object?>{'muted': false, 'volume': 64},
  };
  _expect(
    evalKitModTemplate(
          '{{lyrics.current | default:media.artist}}',
          fallbackCtx,
        ) ==
        'M83',
    'default:<dotted.path> resolves fallback path from context',
  );
  _expect(
    evalKitModBool('audio.muted || audio.volume != 100', fallbackCtx) &&
        !evalKitModBool('audio.muted && audio.volume != 100', fallbackCtx),
    'evalKitModBool supports || and && operators',
  );

  // 10. Stage 3A-3 cross-preset & mac single-core node primitives:
  //     tileGrid, quarterTurns, orientation, borderWidth/borderColorRole,
  //     wavy barStyle (and style alias), multi-series chart + topic extraction.
  final s3a3Node = KitModNode.fromJson(<String, Object?>{
    'id': 'cc_tile_grid',
    'kind': 'tileGrid',
    'columns': 4,
    'gap': 10,
    'borderWidth': 1.5,
    'borderColorRole': 'outlineVariant',
    'children': <Object?>[
      <String, Object?>{
        'id': 'wavy_media',
        'kind': 'bar',
        'style': 'wavy',
        'orientation': 'vertical',
        'quarterTurns': 1,
        'valueExpr': 'media.progress',
      },
      <String, Object?>{
        'id': 'multi_net_chart',
        'kind': 'chart',
        'seriesExprs': <String>[
          'telemetry.network.rxHistory',
          'telemetry.network.txHistory',
        ],
        'seriesColors': <String>['primary', 'tertiaryContainer'],
      },
      <String, Object?>{
        'id': 'convex_tile',
        'kind': 'card',
        'glassProfile': 'convexInteractive',
        'atomOptions': <String, Object?>{
          'w': 2,
          'h': 1,
          'supportedSizes': <String>['1x1', '2x1'],
        },
      },
    ],
  });
  final s3a3Roundtrip = KitModNode.fromJson(s3a3Node.toJson());
  _expect(
    s3a3Roundtrip.kind == KitModNodeKind.tileGrid &&
        s3a3Roundtrip.kind.isContainer &&
        s3a3Roundtrip.borderWidth == 1.5 &&
        s3a3Roundtrip.borderColorRole == 'outlineVariant' &&
        s3a3Roundtrip.children[0].barStyle == 'wavy' &&
        s3a3Roundtrip.children[0].orientation == 'vertical' &&
        s3a3Roundtrip.children[0].quarterTurns == 1 &&
        s3a3Roundtrip.children[1].seriesExprs.length == 2 &&
        s3a3Roundtrip.children[1].seriesColors.length == 2 &&
        s3a3Roundtrip.children[2].glassProfile == 'convexInteractive',
    'Stage 3A-3 tileGrid, wavy bar, vertical orientation, quarterTurns, multi-series chart & convexInteractive round-trip',
  );
  final s3a3Demand = extractKitModTopics(s3a3Roundtrip);
  _expect(
    s3a3Demand.topics.containsAll(<String>{'media', 'telemetry', 'palette'}),
    'extractKitModTopics discovers seriesExprs, HCT borderColorRole & seriesColors: ${s3a3Demand.topics}',
  );
}
